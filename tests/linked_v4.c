// Optional local integration test. See tests/README.md for the exact mGBA build.
#include <mgba-util/vfs.h>
#include <mgba/core/core.h>
#include <mgba/core/version.h>
#include <mgba/gba/core.h>
#include <mgba/internal/gba/gba.h>
#include <mgba/internal/gba/input.h>
#include <mgba/internal/gba/sio/lockstep.h>

static struct mCore *c[2];
static struct GBASIOLockstep linkBus;
static struct GBASIOLockstepNode nodes[2];
static int blocked[2], credit;
static color_t video[2][240 * 160];
static unsigned completedTransfers;
static bool transferFinishing;
static bool recordTransfers, transferOverflow;
static unsigned frameWordCount;
static uint16_t frameWords[64][2];

// Two-node, single-threaded scheduler. The host grants cycles to the guest.
// A mode change (including title reset) must release both waiting cores.
static bool wake(struct mLockstep *l, unsigned mask) {
    if (transferFinishing && l->transferActive == TRANSFER_IDLE &&
        nodes[0].transferFinished && nodes[0].mode == SIO_MULTI &&
        nodes[1].mode == SIO_MULTI) {
        ++completedTransfers;
        if (recordTransfers) {
            if (frameWordCount < 64) {
                frameWords[frameWordCount][0] = linkBus.multiRecv[0];
                frameWords[frameWordCount][1] = linkBus.multiRecv[1];
                ++frameWordCount;
            } else {
                transferOverflow = true;
            }
        }
        transferFinishing = false;
    }
    blocked[0] = 0;
    return true;
}
static bool pauseHost(struct mLockstep *l, unsigned mask) {
    if (l->transferActive == TRANSFER_FINISHED && nodes[0].mode == SIO_MULTI &&
        nodes[1].mode == SIO_MULTI)
        transferFinishing = true;
    blocked[0] = 1;
    return true;
}
static void post(struct mLockstep *l, int id, int32_t t) {
    if (!id && nodes[1].mode > SIO_MULTI)
        return;
    credit += t;
    if (!id && blocked[1]) {
        nodes[1].nextEvent += credit;
        blocked[1] = 0;
    }
}
static int32_t use(struct mLockstep *l, int id, int32_t t) {
    credit -= t;
    blocked[1] = credit <= 0 && nodes[1].mode == nodes[0].mode && nodes[1].mode <= SIO_MULTI;
    return credit;
}
static int32_t left(struct mLockstep *l, int id) { return credit; }
static void unload(struct mLockstep *l, int id) {
    blocked[0] = blocked[1] = credit = 0;
    transferFinishing = false;
}

// Read-only v4 observations, relative to IWRAM.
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

static unsigned keys(int i) {
    if ((i == 1 && frame >= 480 && frame < 486) || (frame >= 960 && frame < 966))
        return KEY(START) | KEY(SELECT);
    if (frame >= 360 && frame < 390 && !i)
        return KEY(RIGHT);
    if (frame >= 420 && frame < 450 && i)
        return KEY(LEFT);
    if (frame % 30 >= 4 || H(i, 0x6000) == 0x4f50)
        return 0;
    if (frame >= 966 || R(i, 0x6004) != 1)
        return KEY(START);
    int cursor = R(i, 0x1491);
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
            if (!blocked[i] && (blocked[!i] || c[i]->frameCounter(c[i]) <= (unsigned)frame))
                c[i]->runLoop(c[i]);
    }
}

// Check native room, assigned roles, live timers and the X component of
// each committed remote snapshot against the opposite local position.
static void linked(void) {
    for (int i = 0; i < 2; i++) {
        CHECK(H(i, 0x6000) == 0x4f50 && R(i, 0x2c) == 2 && R(i, 0x2d) == 18);
        CHECK(R(i, 0x6008) == (i ? 17 : 1) && R(i, 0x600c) > 0);
#ifdef COOP_V5
        unsigned remoteX = H(i, 0x6028) & 0xfff;
        unsigned localX = H(!i, 0x125a) & 0xfff;
        unsigned remoteY = H(i, 0x602a) & 0x7ff;
        unsigned localY = H(!i, 0x125c) & 0x7ff;
        CHECK(remoteX <= localX && localX - remoteX < 8);
        CHECK(remoteY <= localY && localY - remoteY < 8);
#else
        CHECK((H(i, 0x6028) & 0xfff) == H(!i, 0x125a));
#endif
    }
}

int main(int argc, char **argv) {
    void *before[2] = {NULL, NULL};
    FILE *metrics = NULL;
    CHECK((argc == 2 || argc == 3) && !strcmp(projectVersion, "0.10.5"));
    if (argc == 3) {
        metrics = fopen(argv[2], "wx");
        CHECK(metrics);
    }
    struct mLockstep *l = &linkBus.d;
    mLockstepInit(l);
    GBASIOLockstepInit(&linkBus);
    l->signal = wake;
    l->wait = pauseHost;
    l->addCycles = post;
    l->useCycles = use;
    l->unusedCycles = left;
    l->unload = unload;
    for (int i = 0; i < 2; i++) {
        struct mCore *p = c[i] = GBACoreCreate();
        CHECK(p && p->init(p));
        mCoreInitConfig(p, NULL);
        p->setVideoBuffer(p, video[i], 240);
        CHECK(mCoreLoadFile(p, argv[1]));
        CHECK(p->loadSave(p, VFileMemChunk(NULL, 0)));
        seedStory(i);
        GBASIOLockstepNodeCreate(&nodes[i]);
        CHECK(GBASIOLockstepAttachNode(&linkBus, &nodes[i]));
        struct GBA *g = p->board;
        GBASIOSetDriver(&g->sio, &nodes[i].d, SIO_MULTI);
        GBASIOSetDriver(&g->sio, &nodes[i].d, SIO_NORMAL_32);
    }
    for (frame = 0; frame < 1150; frame++) {
        if (frame == 180 || frame == 1140) {
            for (int i = 0; i < 2; i++) {
                CHECK(R(i, 0x6004) == 1 && !H(i, 0x6000));
                void *s = snapshot(c[i]);
                if (frame == 180)
                    before[i] = s;
                else {
                    CHECK(!memcmp(before[i], s, 32768));
                    free(s);
                    free(before[i]);
                }
            }
        }
        if (frame == 272)
            for (int i = 0; i < 2; i++)
                CHECK(R(i, 0x1491) == 5); // LINK MODE selected
        if (frame == 360 || frame == 420 || frame == 480 || frame == 930) {
            linked();
            CHECK(H(0, 0x125a) == (frame == 360 ? 0x400 : 0x4fc));
            CHECK(H(1, 0x125a) == (frame == 480 ? 0x25e : 0x300));
            fprintf(stderr, "frame %d: reciprocal positions match\n", frame);
        }
        if (frame == 570)
            CHECK(H(0, 0x6000) == 0x4f50 && !R(0, 0x600c) && !H(1, 0x6000));
        if (frame == 1050)
            for (int i = 0; i < 2; i++)
                CHECK(!H(i, 0x6000) && !R(i, 0x6004));
        unsigned beforeTransfers = completedTransfers;
        recordTransfers = metrics && frame >= 360 && frame < 480;
        frameWordCount = 0;
        transferOverflow = false;
        advance();
        if (recordTransfers) {
            CHECK(!transferOverflow && frameWordCount == completedTransfers - beforeTransfers);
            CHECK(fprintf(metrics,
                          "{\"frame\":%d,\"completed\":%u,\"local\":[%u,%u],"
                          "\"remote\":[%u,%u],\"tx_pose\":[%u,%u],"
                          "\"tx_y\":[%u,%u],\"timer\":[%u,%u],\"wire\":[",
                          frame, completedTransfers - beforeTransfers,
                          H(0, 0x125a), H(1, 0x125a),
                          H(0, 0x6028) & 0xfff, H(1, 0x6028) & 0xfff,
#ifdef COOP_V5
                          R(0, 0x124b), R(1, 0x124b),
                          H(0, 0x125c), H(1, 0x125c),
#else
                          H(0, 0x601c) & 63, H(1, 0x601c) & 63,
                          H(0, 0x601a) & 0x7ff, H(1, 0x601a) & 0x7ff,
#endif
                          R(0, 0x600c), R(1, 0x600c)) > 0);
            for (unsigned i = 0; i < frameWordCount; i++)
                CHECK(fprintf(metrics, "%s[%u,%u]", i ? "," : "",
                              frameWords[i][0], frameWords[i][1]) > 0);
            CHECK(fputs("]}\n", metrics) >= 0);
        }
    }
    if (metrics)
        CHECK(!fclose(metrics));
    for (int i = 0; i < 2; i++) {
        mCoreConfigDeinit(&c[i]->config);
        c[i]->deinit(c[i]);
    }
    mLockstepDeinit(l);
    fprintf(stderr,
            "PASS mGBA %s: story start, menu, room, movement, timeout, rejoin, title and both "
            "32768-byte save comparisons\n",
            projectVersion);
}
