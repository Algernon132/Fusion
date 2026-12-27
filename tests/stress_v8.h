// Included by linked_v6.c only for the opt-in v8 soak. No game memory writes.
// Drive controller keys and optionally detach the guest peripheral. Emit numeric observations to stderr, never video.
#include <mgba/internal/arm/arm.h>
#include <time.h>

static uint32_t rng;
static unsigned action[2];

static uint32_t randomWord(void) {
    rng ^= rng << 13;
    rng ^= rng >> 17;
    rng ^= rng << 5;
    return rng;
}

static unsigned play(int i, int t) {
    // Repeat an encounter, a weapon sweep, then five independent 100-frame
    // actions. Quiet tail lets old effects expire before the next round.
    int phase = t % 900;
    if (phase < 10)
        return !i ? KEY(L) | (phase >= 4 ? KEY(SELECT) : 0) : 0;
    if (phase < 20)
        return phase == 15 ? (i ? KEY(RIGHT) : KEY(LEFT)) : 0;
    if (phase < 150)
        return (phase >= 30 && phase < 34) || (phase >= 46 && phase < 136) ? KEY(B) : 0;
    if (phase < 170)
        return KEY(R) | (phase >= 160 && phase < 164 ? KEY(B) : 0);
    if (phase < 300) {
        if ((phase >= 180 && phase < 190) || (phase >= 200 && phase < 210))
            return KEY(DOWN);
        if (phase >= 222 && phase < 226)
            return KEY(B);
        return phase >= 270 ? KEY(UP) : 0;
    }
    if (phase >= 800)
        return 0;
    int k = phase % 100;
    if (!k)
        action[i] = randomWord();
    unsigned move = action[i] & 1 ? KEY(LEFT) : KEY(RIGHT);
    unsigned walk = k < 20 + (int)((action[i] >> 8) % 60) ? move : 0;
    switch ((action[i] >> 1) % 6) {
    case 0:
        return walk | (k < 40 ? KEY(A) : 0);
    case 1:
        return walk | (k % 14 < 4 ? KEY(B) : 0);
    case 2:
        return walk | (k < 88 ? KEY(B) : 0);
    case 3:
        return walk | (k < 30 ? KEY(R) : 0) | (k >= 12 && k < 16 ? KEY(B) : 0);
    case 4:
        if (k < 10 || (k >= 20 && k < 30))
            return KEY(DOWN);
        if (k >= 80)
            return KEY(UP);
        return walk | (k >= 42 && k < 46 ? KEY(B) : 0);
    default:
        return walk | (k < 35 ? KEY(A) : 0) | (k % 20 < 4 ? KEY(B) : 0);
    }
}

static unsigned reenter(int i, int t) {
    if (t < 6)
        return KEY(START) | KEY(SELECT);
    if (t % 30 >= 4 || H(i, 0x6000) == 0x4f50)
        return 0;
    if (R(i, 0x6004) != 1)
        return KEY(START);
    int cursor = R(i, 0x1491);
    return cursor < 4 ? KEY(DOWN) : cursor == 4 ? KEY(RIGHT) : KEY(A);
}

static void observe(int i, unsigned buttons) {
    int x = ((int)H(i, 0x6050) - H(i, 0x1228)) / 4;
    int y = ((int)H(i, 0x6054) - H(i, 0x122a)) / 4;
    int pixels = -1;
    if (x >= 20 && x < 220 && y >= 48 && y <= 152)
        pixels = countPixels(i, x - 20, y - 48, 40, 56, 0x841884);
    unsigned local = 0, remote = 0, invalid = 0, weapons = 0;
    for (int s = 0; s < 16; ++s) {
        unsigned kind = R(i, 0x6484 + 16 * s);
        unsigned ttl = R(i, 0x658c + 16 * s);
        unsigned effect = R(i, 0x658d + 16 * s);
        if (kind)
            local |= 1u << s;
        if (ttl) {
            remote |= 1u << s;
            if (effect >= 1 && effect <= 4)
                weapons |= 1u << (effect - 1);
            if (!effect || effect > 4 || ttl > (effect == 4 ? 70 : 22))
                invalid++;
        }
        if (kind > 4)
            invalid++;
    }
    // Tail of the menu-cleared private window after the last effect slot.
    int dirty = 0;
    for (int a = 0x6680; a < 0x6800; a += 4)
        dirty |= c[i]->busRead32(c[i], 0x03000000 + a) != 0;
    struct GBA *gba = c[i]->board;
    int values[] = {buttons,
                    H(i, 0x6000),
                    R(i, 0x6034),
                    R(i, 0x6040),
                    R(i, 0x600c),
                    R(i, 0x6008),
                    H(i, 0x125a),
                    H(i, 0x125c),
                    H(i, 0x6028) & 4095,
                    H(i, 0x602a) & 2047,
                    R(i, 0x6080),
                    R(i, 0x6088),
                    R(i, 0x6074),
                    R(i, 0x6070),
                    H(i, 0x6090),
                    H(i, 0x1310),
                    R(i, 0x11ee),
                    R(i, 0x6030),
                    pixels,
                    local,
                    remote,
                    weapons,
                    invalid,
                    dirty,
                    gba->cpu->gprs[13],
                    c[i]->frameCounter(c[i])};
    for (size_t j = 0; j < sizeof(values) / sizeof(*values); ++j)
        fprintf(stderr, ",%d", values[j]);
}

// Remove only the guest's peripheral. Its core and the host keep running.
// Do not write either game's serial registers or synthesize a ready bit.
static void cableStep(int age, unsigned input[2]) {
    if (!age) {
        c[1]->setPeripheral(c[1], mPERIPH_GBA_LINK_PORT, NULL);
        GBASIOLockstepCoordinatorDetach(&bus, &nodes[1]);
    }
    if (age == 150) {
        blocked[1] = 0;
        memset(&nodes[1], 0, sizeof(nodes[1]));
        GBASIOLockstepDriverCreate(&nodes[1], &users[1]);
        GBASIOLockstepCoordinatorAttach(&bus, &nodes[1]);
        c[1]->setPeripheral(c[1], mPERIPH_GBA_LINK_PORT, &nodes[1].d);
    }
    if (age >= 0 && age < 150) {
        // Without lockstep, stop each core separately at its frame boundary.
        for (int i = 0; i < 2; ++i) {
            c[i]->setKeys(c[i], input[i]);
            unsigned limit = 2000000;
            while (c[i]->frameCounter(c[i]) <= (unsigned)frame) {
                CHECK(--limit);
                c[i]->runLoop(c[i]);
            }
        }
    } else {
        advanceKeys(input[0], input[1]);
    }
}

static void soak(void **before, int length, unsigned seed, int detach) {
    rng = seed;
    // Guest leaves once, then host leaves once. Both return via normal keys.
    for (int t = 0; t < length + 200; ++t, ++frame) {
        int gap = -1, leaving = -1;
        for (int n = 1; n <= 2; ++n) {
            int age = t - length * n / 3;
            if (age >= 0 && age < 480) {
                gap = age;
                leaving = 2 - n;
            }
        }
        unsigned input[2];
        for (int i = 0; i < 2; ++i) {
            if (t >= length)
                input[i] = t < length + 6          ? KEY(START) | KEY(SELECT)
                           : (t - length) % 30 < 4 ? KEY(START)
                                                   : 0;
            else if (gap >= 0)
                input[i] = i == leaving ? reenter(i, gap) : 0;
            else
                input[i] = play(i, t);
        }
        int cableAge = detach ? t - length / 2 : -1;
        if (cableAge >= 330 && cableAge < 810) {
            input[0] = 0;
            input[1] = reenter(1, cableAge - 330);
        }
        if (cableAge == 329)
            fprintf(stderr, "SIO,%u,%u\n", c[0]->busRead16(c[0], 0x04000128),
                    c[1]->busRead16(c[1], 0x04000128));
        clock_t start = clock();
        cableStep(cableAge, input);
        long us = (long)((clock() - start) * 1000000.0 / CLOCKS_PER_SEC);
        fprintf(stderr, "S,%d,%d,%d,%ld", t, gap, leaving, us);
        for (int i = 0; i < 2; ++i)
            observe(i, input[i]);
        fputc('\n', stderr);
    }
    for (int i = 0; i < 2; ++i) {
        CHECK(R(i, 0x6004) == 1 && !H(i, 0x6000));
        void *after = snapshot(c[i]);
        CHECK(!memcmp(before[i], after, 32768));
        free(after);
        free(before[i]);
    }
    fprintf(stderr, "SAVES_OK\n");
}
