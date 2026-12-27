// Run with tests/run_linked_v6.sh and a private v6 build.
#include <mgba-util/vfs.h>
#include <mgba/core/core.h>
#include <mgba/core/version.h>
#include <mgba/gba/core.h>
#include <mgba/internal/gba/gba.h>
#include <mgba/internal/gba/input.h>
#include <mgba/internal/gba/sio/lockstep.h>

static struct mCore *c[2];
static struct GBASIOLockstepCoordinator bus;
static struct GBASIOLockstepDriver nodes[2];
static struct mLockstepUser users[2];
static int blocked[2];
static mColor video[2][240 * 160];
static void pauseNode(struct mLockstepUser *u) { blocked[u - users] = 1; }
static void wakeNode(struct mLockstepUser *u) { blocked[u - users] = 0; }
static int playerId(struct mLockstepUser *u) { return u - users; }

// Read-only v6 observations, relative to IWRAM.
#define R(i, a) c[i]->busRead8(c[i], 0x03000000 + (a))
#define H(i, a) c[i]->busRead16(c[i], 0x03000000 + (a))

#define KEY(k) (1u << GBA_KEY_##k)
#define CHECK(expr)                                                                            \
    do {                                                                                       \
        if (!(expr)) {                                                                         \
            fprintf(stderr, "FAIL at frame %d: %s\n", frame, #expr);                           \
            exit(1);                                                                           \
        }                                                                                      \
    } while (0)
static int frame = -1;


static void *snapshot(struct mCore *p) {
    void *s = NULL;
    CHECK(p->savedataClone(p, &s) == 32768 && s);
    return s;
}

// Use private, memory-backed saves. Boot twice to include normal startup writes,
// then start the first story slot with Start pulses before testing Link Mode.
static void seedStory(int i) {
    struct mCore *p = c[i];
    p->reset(p);
    for (int j = 0; j < 180; j++) {
        p->setKeys(p, j % 30 < 4 ? KEY(START) : 0);
        p->runFrame(p);
    }
    void *blank = snapshot(p);
    p->reset(p);
    for (int j = 0; j < 1500; j++) {
        p->setKeys(p, j % 30 < 4 ? KEY(START) : 0);
        p->runFrame(p);
    }
    CHECK(!H(i, 0x6000) && H(i, 0x125a) == 0x640);
    void *story = snapshot(p);
    int changes = 0;
    for (int j = 0; j < 32768; j++)
        changes += ((unsigned char *)story)[j] != ((unsigned char *)blank)[j];
    // Two boots without starting a story changed 48 bytes in the control.
    CHECK(changes > 48);
    free(blank);
    free(story);
    p->reset(p);
}

// Start one copy late to distinguish room entry from serial clock skew.
static int late = -1;
static unsigned keys(int i) {
    if (frame >= 1110 && frame < 1116)
        return KEY(START) | KEY(SELECT);
    if (i == 1 && frame >= 570 && frame < 576)
        return KEY(START) | KEY(SELECT);
    if (frame >= 1015 && frame < 1100)
        return i ? KEY(LEFT) : KEY(RIGHT);
    if (frame >= 400 && frame < 430 && !i)
        return KEY(RIGHT);
    if (frame >= 460 && frame < 490 && i)
        return KEY(LEFT);
    if (frame % 30 >= 4 || H(i, 0x6000) == 0x4f50)
        return 0;
    if (frame >= 1116 || R(i, 0x6004) != 1)
        return KEY(START);
    int cursor = R(i, 0x1491);
    if (cursor == 5 && frame < (i == late ? 320 : 290))
        return 0;
    if (cursor < 4)
        return KEY(DOWN);
    return cursor == 4 ? KEY(RIGHT) : KEY(A);
}

// Advance runnable cores cooperatively. Allow the peer to release a waiting
// node across a frame boundary. All link words and interrupts come from mGBA.
static void advance(void) {
    for (int i = 0; i < 2; i++)
        c[i]->setKeys(c[i], keys(i));
    unsigned limit = 2000000;
    while (c[0]->frameCounter(c[0]) <= (unsigned)frame ||
           c[1]->frameCounter(c[1]) <= (unsigned)frame) {
        CHECK(--limit);
        for (int i = 0; i < 2; i++)
            if (!blocked[i])
                c[i]->runLoop(c[i]);
    }
}

// Distinct blue/purple shades on the real local and tinted remote suits.
// mGBA 0.11.0 uses a 32-bit software framebuffer here.
static int countPixels(int i, int x, int y, int w, int h, unsigned color) {
    int count = 0;
    for (int row = y; row < y + h; ++row)
        for (int col = x; col < x + w; ++col)
            count += (video[i][240 * row + col] & 0xffffff) == color;
    return count;
}

static void linked(void) {
    for (int i = 0; i < 2; ++i) {
        CHECK(R(i, 0x6034) == 4 && R(i, 0x6040) && R(i, 0x600c));
        CHECK(R(i, 0x6008) == (i ? 17 : 1));
        CHECK((H(i, 0x6028) & 4095) == (H(!i, 0x125a) & ~7));
        CHECK((H(i, 0x602a) & 2047) == (H(!i, 0x125c) & ~7));
        if (frame == 390) {
            CHECK(H(i, 0x125a) == (i ? 768 : 1024));
            int camera = H(i, 0x1228);
            int local = (H(i, 0x125a) - camera) / 4;
            int remote = (H(!i, 0x125a) - camera) / 4;
            CHECK(local >= 16 && local <= 224 && remote >= 16 && remote <= 224);
            CHECK(countPixels(i, local - 16, 100, 32, 44, 0x841842) > 20);
            CHECK(countPixels(i, remote - 16, 100, 32, 44, 0x841884) > 20);
        }
    }
}

int main(int argc, char **argv) {
    void *before[2] = {NULL, NULL};
    CHECK(argc == 4 && !strcmp(projectVersion, "0.11.0"));
    int offset = atoi(argv[2]);
    late = atoi(argv[3]);
    CHECK(offset >= 0 && offset < 300 && late >= -1 && late <= 1);
    GBASIOLockstepCoordinatorInit(&bus);
    for (int i = 0; i < 2; i++) {
        struct mCore *p = c[i] = GBACoreCreate();
        CHECK(p && p->init(p));
        mCoreInitConfig(p, NULL);
        p->setVideoBuffer(p, video[i], 240);
        CHECK(mCoreLoadFile(p, argv[1]));
        CHECK(p->loadSave(p, VFileMemChunk(NULL, 0)));
        seedStory(i);
        if (i)
            for (int n = 0; n < offset; ++n)
                p->runLoop(p);
        users[i].sleep = pauseNode;
        users[i].wake = wakeNode;
        users[i].requestedId = playerId;
        GBASIOLockstepDriverCreate(&nodes[i], &users[i]);
        GBASIOLockstepCoordinatorAttach(&bus, &nodes[i]);
        p->setPeripheral(p, mPERIPH_GBA_LINK_PORT, &nodes[i].d);
    }
    for (frame = 0; frame < 1300; ++frame) {
        if (frame == 180 || frame == 1290) {
            for (int i = 0; i < 2; ++i) {
                CHECK(R(i, 0x6004) == 1 && !H(i, 0x6000));
                void *save = snapshot(c[i]);
                if (frame == 180)
                    before[i] = save;
                else {
                    CHECK(!memcmp(before[i], save, 32768));
                    free(save);
                    free(before[i]);
                }
            }
        }
        if (frame == 285) {
            for (int i = 0; i < 2; ++i) {
                CHECK(R(i, 0x1491) == 5);
                CHECK(countPixels(i, 102, 141, 18, 19, 0x0029ef) > 10);
            }
        }
        if (frame == 390 || frame == 456 || frame == 545 || frame == 1010)
            linked();
        if (frame == 1095) {
            for (int i = 0; i < 2; ++i) {
                CHECK(R(i, 0x6060) == 2);
                CHECK(countPixels(i, i ? 228 : 4, 76, 8, 8, 0x00ffff) > 8);
            }
        }
        if (frame == 660)
            CHECK(!R(0, 0x600c) && !R(0, 0x6040) && !H(1, 0x6000));
        advance();
    }
    for (int i = 0; i < 2; ++i) {
        c[i]->setPeripheral(c[i], mPERIPH_GBA_LINK_PORT, NULL);
        GBASIOLockstepCoordinatorDetach(&bus, &nodes[i]);
        mCoreConfigDeinit(&c[i]->config);
        c[i]->deinit(c[i]);
    }
    GBASIOLockstepCoordinatorDeinit(&bus);
    fprintf(stderr, "PASS mGBA %s offset %d late %d: cursor, both suits, movement, arrows, rejoin, saves\n",
            projectVersion, offset, late);
}
