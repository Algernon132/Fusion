#include "checkpoint.h"
#include "session.h"
#include "poses.h"
#include "world.h"
#include <mgba-util/sha1.h>
#include <mgba-util/audio-buffer.h>
#include <mgba-util/vfs.h>
#include <mgba/core/core.h>
#include <mgba/gba/core.h>
#include <mgba/internal/gba/gba.h>
#include <mgba/internal/gba/sio/lockstep.h>
#include "patch.h"
#include <mgba/core/log.h>

static struct WorldStats world;
static struct PoseStats stats;
static bool direct = true;
void setDirect(bool value) { direct = value; }
unsigned poseCount(void) { return stats.consumed; }

static struct mStandardLogger logger;

static struct mCore *cores[2];
static struct GBASIOLockstepCoordinator bus;
static struct GBASIOLockstepDriver nodes[2];
static struct mLockstepUser users[2];
static bool blocked[2];
static uint32_t target;
uint32_t video[2][WIDTH * HEIGHT];

static int player(struct mLockstepUser *u) { return (int)(u - users); }
static void pauseNode(struct mLockstepUser *u) { blocked[player(u)] = true; }
static void wakeNode(struct mLockstepUser *u) { blocked[player(u)] = false; }

static unsigned byteAt(int i, unsigned offset) {
    return cores[i]->busRead8(cores[i], 0x03000000 + offset);
}

int room(int i) { return byteAt(i, 0x2d); }
bool arrived(void) {
    uint32_t token = cores[0]->busRead32(cores[0], 0x030066d0);
    return (token & VISIT_LOADED) && token == cores[1]->busRead32(cores[1], 0x030066d0) &&
           !cores[0]->busRead16(cores[0], 0x030066d4) && !cores[1]->busRead16(cores[1], 0x030066d4);
}
int positionX(int i) { return cores[i]->busRead16(cores[i], 0x0300125a); }
static bool boot = true;

bool paired(void) {
    for (int i = 0; i < 2; ++i)
        if (byteAt(i, 0x6034) != 4 || byteAt(i, 0x6008) != 1 + 16*i ||
            ((boot || !direct) && !byteAt(i, 0x6040)) || !byteAt(i, 0x600c)) return false;
    return true;
}

static struct Checkpoint *manualPoint, *roomPoint;
static uint32_t lastRoomToken;
static unsigned retries;
static bool failed;

unsigned retryCount(void) { return retries; }

static bool stablePair(void) {
    if (failed || !paired() || room(0) != room(1) || byteAt(0, 0x2c) != byteAt(1, 0x2c) ||
        byteAt(0, 0xb87) != byteAt(1, 0xb87)) return false;
    for (int i = 0; i < 2; ++i) {
        struct mCore *p = cores[i];
        if (p->busRead32(p, 0x03006000) != 0x434f4f50 ||
            p->busRead32(p, 0x030066d4) || p->busRead32(p, 0x030060d4) ||
            p->busRead16(p, 0x03000be0) != 2 || !p->busRead16(p, 0x03001310)) return false;
    }
    return arrived() || (!room(0) && !cores[0]->busRead32(cores[0], 0x030066d0)
                         && !cores[1]->busRead32(cores[1], 0x030066d0));
}

static bool remember(struct Checkpoint **slot) {
    if (!stablePair()) return false;
    struct Checkpoint *next = capturePair(cores, target, &world, &stats);
    if (!next) return false;
    discardPair(*slot);
    *slot = next;
    return true;
}

bool pairKnockedOut(void) {
    if (!roomPoint || failed) return false;
    for (int i = 0; i < 2; ++i)
        if (cores[i]->busRead32(cores[i], 0x03006000) == 0x434f4f50 &&
            (byteAt(i, 0x1245) == 62 || byteAt(i, 0xbe0) == 5)) return true;
    return false;
}

bool markPair(void) { return remember(&manualPoint); }

bool retryPair(bool manual) {
    struct Checkpoint *point = manual ? manualPoint : roomPoint;
    if (!point || failed) return false;
    if (!restorePair(point, cores, nodes, blocked, &target, &world, &stats)) {
        failed = true; // Never advance a partially restored pair.
        return false;
    }
    if (manual) {
        // A manual rewind invalidates the automatic slot from the future.
        discardPair(roomPoint);
        roomPoint = NULL;
    }
    ++retries;
    return true;
}

const char *startSession(FILE *file) {
    static unsigned char rom[8 * 1024 * 1024];
    unsigned char digest[20];
    if (!file || fread(rom, 1, sizeof rom, file) != sizeof rom ||
        fgetc(file) != EOF || ferror(file)) return "Select an uncompressed 8 MiB US Fusion ROM.";
    sha1Buffer(rom, sizeof rom, digest);
    if (memcmp(digest, expected, sizeof digest)) return "Expected clean US Fusion. Already patched images cannot be used.";
    patch(rom);
    mStandardLoggerInit(&logger);
    logger.logToStdout = false;
    mLogSetDefaultLogger(&logger.d);
    GBASIOLockstepCoordinatorInit(&bus);
    for (int i = 0; i < 2; i++) {
        struct mCore *p = cores[i] = GBACoreCreate();
        if (!p || !p->init(p)) return "Could not initialize mGBA.";
        mCoreInitConfig(p, NULL);
        p->setVideoBuffer(p, video[i], WIDTH);
        if (!p->loadROM(p, VFileMemChunk(rom, sizeof rom)) ||
            !p->loadSave(p, VFileMemChunk(NULL, 0))) return "Could not load private game memory.";
        p->reset(p);
        users[i].sleep = pauseNode;
        users[i].wake = wakeNode;
        users[i].requestedId = player;
        GBASIOLockstepDriverCreate(&nodes[i], &users[i]);
        GBASIOLockstepCoordinatorAttach(&bus, &nodes[i]);
        p->setPeripheral(p, mPERIPH_GBA_LINK_PORT, &nodes[i].d);
    }
    logger.d.filter->defaultLevels = mLOG_FATAL | mLOG_ERROR;
    return NULL;
}

// Use actual menu input until Link Mode boots. Never synthesize gameplay input.
static unsigned menu(int i) {
    if (target % 30 >= 4 || byteAt(i, 0x6000) == 0x50) return 0;
    if (byteAt(i, 0x6004) != 1) return KEY(START);
    int cursor = byteAt(i, 0x1491);
    if (cursor < 4) return KEY(DOWN);
    return cursor == 4 ? KEY(RIGHT) : KEY(A);
}

bool advanceSession(unsigned p1, unsigned p2) {

    if (failed) return false;
    if (boot && paired()) boot = false;
    if (!boot) {
        uint32_t token = cores[0]->busRead32(cores[0], 0x030066d0);
        if ((!roomPoint || token != lastRoomToken) && remember(&roomPoint)) lastRoomToken = token;
        bool enabled = direct && paired();
        syncWorld(cores, &world, enabled);
        syncPoses(cores, &stats, enabled);
    }
    cores[0]->setKeys(cores[0], boot ? menu(0) : p1);
    cores[1]->setKeys(cores[1], boot ? menu(1) : p2);
    // A peer already over the boundary may need to release a sleeping core.
    ++target;
    unsigned budget = 2000000;
    while ((int32_t)(cores[0]->frameCounter(cores[0]) - target) < 0 ||
           (int32_t)(cores[1]->frameCounter(cores[1]) - target) < 0) {
        if (!--budget || (blocked[0] && blocked[1])) return false;
        for (int i = 0; i < 2; i++)
            if (!blocked[i]) cores[i]->runLoop(cores[i]);
    }
    return true;
}

unsigned sampleRate(void) { return cores[0]->audioSampleRate(cores[0]); }
size_t takeAudio(int16_t *samples, size_t frames) {
    mAudioBufferClear(cores[1]->getAudioBuffer(cores[1]));
    return mAudioBufferRead(cores[0]->getAudioBuffer(cores[0]), samples, frames);
}

void endSession(void) {
    discardPair(manualPoint);
    discardPair(roomPoint);
    for (int i = 0; i < 2; i++) {
        struct mCore *p = cores[i];
        p->setPeripheral(p, mPERIPH_GBA_LINK_PORT, NULL);
        GBASIOLockstepCoordinatorDetach(&bus, &nodes[i]);
        mCoreConfigDeinit(&p->config);
        p->deinit(p);
    }
    GBASIOLockstepCoordinatorDeinit(&bus);
    mLogSetDefaultLogger(NULL);
    mStandardLoggerDeinit(&logger);
}

struct PlaytestInfo playtestInfo(int i) {
    return (struct PlaytestInfo){
        byteAt(i, 0x2c), room(i), byteAt(i, 0xb87),
        cores[i]->busRead16(cores[i], 0x030066d0), byteAt(i, 0x6ae) & 31, (byteAt(i, 0x131c) & 64) != 0
    };
}
