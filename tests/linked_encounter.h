#ifdef COOP_V15
#define NAV_STAGE(i) R(i, 0x60e5)
#else
#define NAV_STAGE(i) R(i, 0x60e4)
#endif
#include "route_keys.h"

#ifdef COOP_V16
static void checkBurst(int i) {
    // Check visits after both players have had time to finish each load.
    if (frame == 2440 || frame == 3120 || frame == 4800 || frame == 10190) {
        unsigned token = H(i, 0x66d0);
        CHECK((token & 32) && (token >> 6));
        CHECK(token == H(!i, 0x66d0) && token == H(i, 0x66c8));
        CHECK(!H(i, 0x66d4) && H(i, 0x66dc));
        CHECK(R(i, 0x2d) == R(!i, 0x2d));
        if (frame == 2440) CHECK((token & 31) == 6);
        if (frame == 3120) CHECK((token & 31) == 9);
        if (frame == 4800) CHECK((token & 31) == 6 && (token >> 6) > 8);
        if (frame == 10190) CHECK((token & 31) == 5);
    }
    static unsigned start[2][3];
    if (frame == 3200)
        for (int k = 0; k < 3; k++) start[i][k] = H(i, 0x66b4 + 4*k);
    if (frame == 3600) {
        unsigned mainWords = H(i, 0x66b4) - start[i][0];
        unsigned extra = H(i, 0x66b8) - start[i][1];
        unsigned rejected = H(i, 0x66bc) - start[i][2];
        fprintf(stderr, "400 bay frames P%d main=%u extra=%u rejected=%u\n",
                i+1, mainWords, extra, rejected);
        CHECK(mainWords >= 380 && mainWords <= 405);
        CHECK(extra >= 1000 && extra <= 1210 && rejected < 200);
        CHECK(R(i, 0x66c0) == 71);
    }
    // Allow the acknowledged transfer to finish before testing the return.
    static int seen[2][4];
    const int rooms[] = {11, 76, 75, 18};
    const int deadlines[] = {9205, 9515, 9765, 10190};
    for (int k = 0; k < 4; k++) {
        if (frame <= (k ? deadlines[k-1] : 8990) || frame > deadlines[k]) continue;
        if (R(i, 0x2d) == rooms[k] && R(i, 0x60d0)) {
            CHECK(R(i, 0xb87) == 3 && NAV_STAGE(i) == 2 && !H(i, 0x131a));
            seen[i][k] = 1;
        }
        if (frame == deadlines[k]) CHECK(seen[i][k]);
    }
}
#endif

static void checkRoute(void) {
    for (int i = 0; i < 2; ++i) {
        if (frame == 2440)
            CHECK(R(i, 0x2d) == 16 && NAV_STAGE(i) == 2);
        if (frame == 3120) {
            CHECK(R(i, 0x2d) == 71 && R(i, 0x60d0));
            CHECK(R(i, 0x1cd) == 118 && H(i, 0x1c4) == 4);
            CHECK(!H(i, 0x131a) && H(i, 0x1310) == 99);
        }
        if (frame == 3705) {
            CHECK(R(i, 0xb87) == 2);
            CHECK(H(i, 0x6688) == (i ? 4 : 0) && H(i, 0x668c) == (i ? 0 : 4));
        }
#ifdef COOP_V14
        if (frame == 4800) CHECK(R(i, 0x2d) == 16 && NAV_STAGE(i) == 1);
#ifdef COOP_V16
        checkBurst(i);
#else
        if (frame == 9160 || frame == 9490 || frame == 9730 || frame == 10100) {
            int room = frame == 9160 ? 11 : frame == 9490 ? 76 : frame == 9730 ? 75 : 18;
            CHECK(R(i, 0x2d) == room && R(i, 0x60d0));
            CHECK(R(i, 0xb87) == 3 && NAV_STAGE(i) == 2);
            CHECK(!H(i, 0x131a));
        }
#endif
#else
        if (frame == 4380) {
            CHECK(R(i, 0x2d) == 38 && R(i, 0x60d0) && R(i, 0x1cd) == 58);
            CHECK(R(i, 0x131b) & 1);
            CHECK(H(i, 0x1c4) > 0 && H(i, 0x1c4) < 150);
            CHECK(H(i, 0x1c4) == H(!i, 0x1c4));
        }
#endif
    }
}
