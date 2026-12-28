#ifdef COOP_V16
#define COOP_V15
#endif
#ifdef COOP_V15
#define COOP_V14
#endif
#ifdef COOP_V14
#define COOP_V13
#endif
#ifdef COOP_V13
#define COOP_V12
#endif
#ifdef COOP_V12
#define COOP_V11
#endif
#ifdef COOP_V11
#define COOP_V10
#endif
// Run with tests/run_linked_v6.sh and a private v6 through v16 build.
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

// Read-only observations, relative to IWRAM.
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
// Keep the same movement/reconnection script after the optional combat test.
#ifdef COOP_V9
#define COOP_V8
#include "linked_waves.h"
#endif
#ifdef COOP_V8
#define COOP_V7
#endif

#ifdef COOP_V10
#ifdef COOP_V13
#include "linked_encounter.h"
#else
#include "linked_route.h"
#endif
#endif

static int timeline(void) {
#ifdef COOP_V10
    if (frame >= ROUTE_END)
        return frame - ROUTE_END + 1110;
    if (frame >= ROUTE_START)
        return ROUTE_START;
#endif
#ifdef COOP_V9
    if (frame >= WAVE_START + WAVE_LENGTH)
        return frame - WAVE_LENGTH - 1080;
    if (frame >= WAVE_START)
        return 390;
#endif
#ifdef COOP_V8
    if (frame >= 1470)
        return frame - 1080;
    if (frame >= 930)
        return 390;
#endif
#ifdef COOP_V7
    if (frame >= 930)
        return frame - 540;
#endif
    return frame;
}

static unsigned keys(int i) {
#ifdef COOP_V10
    if (frame >= ROUTE_START && frame < ROUTE_END)
        return routeKeys(i);
#endif
#ifdef COOP_V9
    if (frame >= WAVE_START && frame < WAVE_START + WAVE_LENGTH)
        return waveKeys(i, frame - WAVE_START);
#endif
#ifdef COOP_V8
    if (frame >= 930 && frame < 1470) {
        if (frame == 932)
            return i ? KEY(RIGHT) : KEY(LEFT);
        if (!i && (frame == 945 || frame == 946))
            return KEY(L) | (frame == 946 ? KEY(SELECT) : 0);
        if (i && frame >= 1146 && frame < 1184)
            return KEY(A);
        // Hold through skewed VBlank boundaries so both cores sample B.
        int fire = i ? 1080 : 1110;
        if (frame >= fire && frame < fire + 4)
            return KEY(B);
        if (frame >= 1220 && frame < 1310)
            return KEY(B);
        return 0;
    }
#endif
#ifdef COOP_V7
    if (frame >= 390 && frame < 930) {
        if (frame == 391)
            return i ? KEY(RIGHT) : KEY(LEFT);
        if (frame == 395 && !i)
            return KEY(SELECT);
        if ((frame == 410 && i) || (frame == 440 && !i))
            return KEY(B);
        if (frame >= 460 && frame < 550)
            return KEY(B);
        if (frame >= 595 && frame <= 603)
            return KEY(R) | (frame == 603 ? KEY(B) : 0);
        if ((frame >= 650 && frame < 662) || (frame >= 670 && frame < 678))
            return KEY(DOWN);
        if (frame >= 692 && frame < 696)
            return KEY(B);
        if ((frame >= 770 && frame < 780) || (frame >= 790 && frame < 800))
            return KEY(UP);
        if (frame >= 810 && frame < 830)
            return KEY(UP) | (frame >= 815 ? KEY(B) : 0);
        if (frame >= 850 && frame < 875)
            return KEY(L) | (frame >= 860 ? KEY(B) : 0);
        if (frame == 910 && !i)
            return KEY(SELECT);
        return 0;
    }
#endif
    int tick = timeline();
    if (tick >= 1110 && tick < 1116)
        return KEY(START) | KEY(SELECT);
    if (i == 1 && tick >= 570 && tick < 576)
        return KEY(START) | KEY(SELECT);
    if (tick >= 1015 && tick < 1100)
        return i ? KEY(LEFT) : KEY(RIGHT);
    if (tick >= 400 && tick < 430 && !i)
        return KEY(RIGHT);
    if (tick >= 460 && tick < 490 && i)
        return KEY(LEFT);
    if (tick % 30 >= 4 || H(i, 0x6000) == 0x4f50)
        return 0;
    if (tick >= 1116 || R(i, 0x6004) != 1)
        return KEY(START);
    int cursor = R(i, 0x1491);
    if (cursor == 5 && tick < (i == late ? 320 : 290))
        return 0;
    if (cursor < 4)
        return KEY(DOWN);
    return cursor == 4 ? KEY(RIGHT) : KEY(A);
}

// Advance runnable cores cooperatively. Allow the peer to release a waiting
// node across a frame boundary. All link words and interrupts come from mGBA.
static void advanceKeys(unsigned first, unsigned second) {
    c[0]->setKeys(c[0], first);
    c[1]->setKeys(c[1], second);
    unsigned limit = 2000000;
    while (c[0]->frameCounter(c[0]) <= (unsigned)frame ||
           c[1]->frameCounter(c[1]) <= (unsigned)frame) {
        CHECK(--limit);
        for (int i = 0; i < 2; i++)
            if (!blocked[i])
                c[i]->runLoop(c[i]);
    }
}

static void advance(void) { advanceKeys(keys(0), keys(1)); }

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

#ifdef COOP_V7
static void checkCombat(void) {
    for (int i = 0; i < 2; ++i) {
        CHECK(R(i, 0x6034) == 4 && R(i, 0x6040));
        if (frame == 408 || frame == 429 || frame == 456 || frame == 520) {
            int hp = frame == 408 ? 8 : frame == 429 ? 7 : frame == 456 ? 6 : 4;
            CHECK(R(i, 0x6070) == hp);
            CHECK(countPixels(i, 0, 85, 240, 38, 0x84ff63) == hp * 6);
        }
        if (frame == 580)
            CHECK(!R(i, 0x6070) && R(i, 0x6078) >= 2);
        if (frame == 926)
            CHECK(R(i, 0x6070) == 8 && R(i, 0x6074) == 2 && !R(i, 0x6078));
        if ((frame == 422 && !i) || (frame == 452 && i)) {
            CHECK(R(i, 0x658d) == 1 && R(i, 0x658c));
            CHECK(countPixels(i, 0, 95, 240, 50, 0xffff00) >= 8);
        }
        if (frame == 565) {
            CHECK(R(i, 0x658d) == 2 && R(i, 0x658c));
            CHECK(countPixels(i, 0, 95, 240, 50, 0xff00ff) >= 8);
        }
        if (frame == 624) {
            CHECK(R(i, 0x658d) == 3 && R(i, 0x658c));
            CHECK(countPixels(i, 0, 95, 240, 50, 0x00b5ff) >= 6);
        }
        if (frame == 720) {
            CHECK(R(i, 0x658d) == 4 && R(i, 0x658c));
            CHECK(countPixels(i, 0, 120, 240, 30, 0xffff00) >= 6);
        }
        if (frame == 832 || frame == 878) {
            CHECK(R(i, 0x658d) == 1 && R(i, 0x658c));
            CHECK(countPixels(i, 0, 25, 240, 100, 0xffff00) >= 6);
        }
    }
}
#endif

#ifdef COOP_V8
static void checkSentinel(void) {
    for (int i = 0; i < 2; ++i) {
        CHECK(R(i, 0x6034) == 4 && R(i, 0x6040));
        if (frame == 980 || frame == 1050 || frame == 1128 || frame == 1190 || frame == 1260) {
            int hp = frame < 1100 ? 8 : frame < 1220 ? 6 : 4;
            CHECK(R(i, 0x6088) && R(i, 0x6070) == hp);
            CHECK(countPixels(i, 0, 85, 240, 38, 0x84ff63) == hp * 6);
            CHECK(countPixels(i, 0, 110, 240, 32, 0xf7d6de) >= 12);
            int delta = (int)H(i, 0x6090) - H(!i, 0x6090);
            CHECK(delta >= -8 && delta <= 8);
        }
        if (frame == 1050) {
            CHECK(H(i, 0x6090) == 960);
            CHECK(countPixels(i, 0, 110, 240, 32, 0x2121ff) >= 10);
        }
        if (frame == 1070)
            CHECK(H(i, 0x1310) == 187);
        if (frame == 1100)
            CHECK(R(i, 0x6070) == 7);
        if (frame == 1190) {
            CHECK(H(i, 0x6090) == 832);
            CHECK(H(i, 0x1310) == (i ? 187 : 175));
        }
        if (frame == 1380) {
            CHECK(!R(i, 0x6070) && R(i, 0x6078) == 5);
            CHECK(H(i, 0x1310) == (i ? 175 : 163));
            CHECK(!countPixels(i, 0, 110, 240, 32, 0xf7d6de));
        }
    }
}
#endif

#if defined(COOP_STRESS) && defined(COOP_V11)
#include "stress_v11.h"
#elif defined(COOP_STRESS)
#include "stress_v8.h"
#endif

#ifdef ENCOUNTER_STRESS
#include "link_interrupt.h"
#endif

int main(int argc, char **argv) {
    void *before[2] = {NULL, NULL};
    CHECK(!strcmp(projectVersion, "0.11.0"));
#ifdef COOP_STRESS
    CHECK(argc == 7);
#else
#ifdef ENCOUNTER_STRESS
    CHECK(argc == 5);
    int fault = atoi(argv[4]);
    CHECK(fault == 3480 || fault == 3730 || fault == 4180);
#else
    CHECK(argc == 4);
#endif
#endif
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
    for (frame = 0; timeline() < 1300; ++frame) {
        int tick = timeline();
#ifdef COOP_V10
#ifdef COOP_STRESS
        if (frame == 470) {
            checkRoute();
            routeStress(before, atoi(argv[4]), atoi(argv[6]));
            break;
        }
#endif
        if (frame >= ROUTE_START && frame < ROUTE_END) {
#if defined(COOP_V16) && defined(VISIT_TIMEOUT)
            // Suppress the guest reset witness during the first corridor load.
            // CPU execution, serial exchanges and both watchdogs remain live.
            if (frame >= 650 && frame < 1080)
                c[1]->busWrite32(c[1], 0x030066dc, 0);
            if (frame == 820) {
                CHECK(H(0, 0x66d0) == 98 && H(1, 0x66d0) == 66);
                CHECK(H(0, 0x66d4) && H(1, 0x66d4));
                CHECK(!R(0, 0x60d0) && !R(1, 0x60d0));
            }
            if (frame == 1350) {
                for (int i = 0; i < 2; ++i) {
                    CHECK(!H(i, 0x6000));
                    CHECK(!(c[i]->busRead16(c[i], 0x0400010e) & 128));
                    CHECK(!(c[i]->busRead16(c[i], 0x04000200) & 0xc0));
                    void *after = snapshot(c[i]);
                    CHECK(!memcmp(before[i], after, 32768));
                    free(after);
                    free(before[i]);
                }
                fprintf(stderr, "PASS missing corridor arrival: reset, IRQ cleanup, saves\n");
                return 0;
            }
#endif
            checkRoute();
#ifdef ENCOUNTER_STRESS
            unsigned input[2] = {keys(0), keys(1)};
            if (frame == fault + 140) CHECK(!R(0, 0x600c) && !R(1, 0x600c));
            if (frame == fault + 195) {
                CHECK(R(0, 0x2d) == R(1, 0x2d));
                for (int i = 0; i < 2; ++i) {
                    CHECK(R(i, 0x6034) == 4 && R(i, 0x6040) && R(i, 0x600c));
                    CHECK(R(i, 0x6008) == (i ? 17 : 1));
                }
            }
            cableStep(frame - fault, input, 0);
#else
            advance();
#endif
            continue;
        }
#endif
#ifdef COOP_V9
        if (frame >= WAVE_START && frame < WAVE_START + WAVE_LENGTH) {
            checkWaves(frame - WAVE_START);
            advance();
            continue;
        }
#endif
#ifdef COOP_V8
        if (frame >= 930 && frame < 1470) {
            checkSentinel();
            advance();
            continue;
        }
#endif
#ifdef COOP_V7
        if (frame > 390 && frame < 930) {
            checkCombat();
            advance();
            continue;
        }
        if (tick == 660)
            CHECK(!R(0, 0x6080) && !R(0, 0x6070) && !R(0, 0x658c));
#endif
        if (tick == 180 || tick == 1290) {
#ifdef COOP_V16
            for (int i = 0; i < 2; ++i) {
                CHECK(!(c[i]->busRead16(c[i], 0x0400010e) & 128));
                CHECK(!(c[i]->busRead16(c[i], 0x04000200) & 0xc0));
            }
#endif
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
        if (frame == 390 || tick == 456 || tick == 545 || tick == 1010)
            linked();
#if defined(COOP_STRESS) && !defined(COOP_V11)
        if (frame == 390) {
            soak(before, atoi(argv[4]), strtoul(argv[5], NULL, 10), atoi(argv[6]));
            break;
        }
#endif
        if (tick == 1095) {
            for (int i = 0; i < 2; ++i) {
                CHECK(R(i, 0x6060) == 2);
                CHECK(countPixels(i, i ? 228 : 4, 76, 8, 8, 0x00ffff) > 8);
            }
        }
        if (tick == 660)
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
#ifdef COOP_STRESS
    return 0;
#endif
#ifdef COOP_V7
#ifdef COOP_V8
    fprintf(stderr, "PASS v8 patrol, plasma, dodge, shared damage and KO\n");
#endif
    fprintf(stderr, "PASS v7 projectiles and shared target\n");
#endif
#ifdef COOP_V14
    fprintf(stderr, "PASS mGBA %s offset %d late %d: second briefing, lift round trip, saves\n", projectVersion, offset, late);
#elif defined(COOP_V13)
    fprintf(stderr, "PASS mGBA %s offset %d late %d: bay, boss practice, saves\n", projectVersion, offset, late);
#elif defined(COOP_V10)
    fprintf(stderr, "PASS mGBA %s offset %d late %d: cursor, ship round trip, saves\n",
            projectVersion, offset, late);
#else
    fprintf(stderr, "PASS mGBA %s offset %d late %d: cursor, both suits, movement, arrows, rejoin, saves\n",
            projectVersion, offset, late);
#endif
}
