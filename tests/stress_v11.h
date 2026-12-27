// Live v11 route. Use only controls, the mGBA link peripheral and read-only probes.
#include "link_interrupt.h"

static int faultAge = -1;
static int rawAttach;
static int lap;

static unsigned effects(int i) {
    unsigned mask = 0;
    for (int j = 0; j < 16; j++)
        if (R(i, 0x658c + 16 * j))
            mask |= 1u << j;
    return mask;
}

static int paired(void) {
    for (int i = 0; i < 2; i++)
        if (R(i, 0x6034) != 4 || !R(i, 0x6040) || !R(i, 0x600c) || !R(i, 0x60d0) ||
            R(i, 0x60dc) || H(i, 0xbe0) != 2)
            return 0;
    return R(0, 0x2d) == R(1, 0x2d);
}

static void routeStep(unsigned p1, unsigned p2) {
    unsigned input[2] = {p1, p2};
    cableStep(faultAge, input, rawAttach);
    fprintf(stderr, "R,%d,%d,%d,%d", frame, lap, faultAge, bus.nAttached);
    for (int i = 0; i < 2; i++) {
        int gear = H(i, 0x1310) == 99 && H(i, 0x1312) == 99 && H(i, 0x1314) == 10 &&
                   H(i, 0x1316) == 10 && !H(i, 0x131a) && !R(i, 0x131c);
        int fields[] = {R(i, 0x2d),
                        H(i, 0xbe0),
                        R(i, 0x6034),
                        R(i, 0x6008),
                        R(i, 0x600c),
                        R(i, 0x6040),
                        R(i, 0x60d0),
                        R(i, 0x60d4),
                        R(i, 0x60dc),
                        R(i, 0x6030),
                        H(i, 0x125a),
                        H(i, 0x125c),
                        H(i, 0x6028) & 4095,
                        H(i, 0x602a) & 4095,
                        effects(i),
                        R(i, 0x11ee),
                        gear,
                        c[i]->busRead16(c[i], 0x04000128)};
        for (size_t j = 0; j < sizeof(fields) / sizeof(*fields); j++)
            fprintf(stderr, ",%d", fields[j]);
    }
    fputc('\n', stderr);
    ++frame;
    if (faultAge >= 0)
        ++faultAge;
}

static void idle(int steps) {
    for (int n = 0; n < steps; n++)
        routeStep(0, 0);
}

static void interruptLink(const char *scenario) {
    fprintf(stderr, "CUT,%s,%d,%d,%d,%d,%d,%d\n", scenario, frame, R(0, 0x2d),
            abs((int)H(0, 0x125a) - H(1, 0x125a)), effects(0) | effects(1), R(0, 0x60d4),
            R(0, 0x60dc) | R(1, 0x60dc));
    faultAge = 0;
    // Keep changing the live pose while offline, so replaying a stale
    // pre-cut snapshot cannot satisfy the post-join position check.
    for (int n = 0; n < 150; n++) {
        unsigned move = n >= 82 && n < 104 && !strcmp(scenario, "far") ? KEY(LEFT) : 0;
        routeStep(0, move);
    }
    for (int stable = 0; stable < 30;) {
        CHECK(faultAge < 540);
        routeStep(0, 0);
        stable = paired() ? stable + 1 : 0;
    }
    faultAge = -1;
}

static void travel(int destination, unsigned buttons, int fault) {
    int start = frame;
    while (!paired() || R(0, 0x2d) != destination) {
        CHECK(frame - start < 1000);
        routeStep(paired() ? buttons : 0, 0);
        if (fault == 1 && R(0, 0x60d4)) {
            interruptLink("request");
            fault = 0;
        }
        if (fault == 2 && (R(0, 0x60dc) || R(1, 0x60dc))) {
            interruptLink("fade");
            fault = 0;
        }
    }
    idle(45);
    CHECK(paired() && R(0, 0x2d) == destination);
    fprintf(stderr, "ROOM,%d,%d\n", destination, frame);
}

static void routeStress(void **before, int laps, int raw) {
    rawAttach = raw;
    for (lap = 0; lap < laps; lap++) {
        idle(60);
        interruptLink("idle");
        for (int n = 0; n < 120 && !(effects(0) | effects(1)); n++)
            routeStep(KEY(LEFT) | (n % 20 < 5 ? KEY(B) : 0),
                      KEY(LEFT) | (n % 20 < 5 ? KEY(B) : 0));
        CHECK(effects(0) | effects(1));
        interruptLink("shot");
        for (int n = 0; n < 200 && abs((int)H(0, 0x125a) - H(1, 0x125a)) < 1000; n++)
            routeStep(KEY(LEFT), KEY(RIGHT));
        CHECK(abs((int)H(0, 0x125a) - H(1, 0x125a)) >= 1000);
        interruptLink("far");
        travel(3, KEY(LEFT), 1);
        travel(6, KEY(LEFT), 2);
        travel(7, KEY(SELECT) | KEY(UP), 0);
        for (int n = 0; n < 75; n++)
            routeStep(KEY(LEFT), 0);
        travel(6, KEY(RIGHT), 0);
        travel(3, KEY(SELECT) | KEY(DOWN), 0);
        travel(0, KEY(RIGHT), 0);
        for (int n = 0; n < 125; n++)
            routeStep(KEY(RIGHT), KEY(RIGHT));
    }
    for (int t = 0; t < 200; t++, frame++) {
        unsigned key = t < 6 ? KEY(START) | KEY(SELECT) : t % 30 < 4 ? KEY(START) : 0;
        advanceKeys(key, key);
    }
    for (int i = 0; i < 2; i++) {
        CHECK(R(i, 0x6004) == 1 && !H(i, 0x6000));
        void *after = snapshot(c[i]);
        CHECK(!memcmp(before[i], after, 32768));
        free(before[i]);
        free(after);
    }
    fprintf(stderr, "SAVES_OK\n");
}
