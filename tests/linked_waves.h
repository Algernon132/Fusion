// Insert a complete v9 challenge after the v8 encounter, before rejoin tests.
#define WAVE_START 1470
#define WAVE_LENGTH 1850
static unsigned waveKeys(int i, int t) {
    // Start a challenge and later repeat it without dodging for a team KO.
    int start = t >= 1390 ? 1390 : 10;
    if (!i && t >= start - 2 && t <= start + 2)
        return KEY(R) | (t >= start ? KEY(SELECT) : 0);
    if (!i && t >= 1800 && t < 1804)
        return KEY(SELECT);
    if (!i && t >= 90 && t < 370 && (t - 90) % 128 < 33)
        return KEY(A);
    if (!i && t >= 390 && t < 430)
        return KEY(LEFT);
    if (!i && t >= 480 && t < 512)
        return KEY(RIGHT);
    if (!i && t >= 515 && t < 517)
        return KEY(LEFT);
    if ((t >= 730 && t < 770) || (t >= 1030 && t < 1070))
        return KEY(A);
    if (((t >= 520 && t < 640) || (t >= 795 && t < 960) ||
         (t >= 1100 && t < 1310)) && (t - 520) % 15 < 4)
        return KEY(B);
    return 0;
}

static void checkWaves(int t) {
    for (int i = 0; i < 2; ++i) {
        CHECK(R(i, 0x6034) == 4 && R(i, 0x6040));
        int mode = R(i, 0x6088);
        int hp = R(i, 0x6070);
        int energy = H(i, 0x1310);
        int down = R(i, 0x60a0);
        int partner = R(i, 0x60a4);
        if (t == 50 || t == 1440)
            CHECK(mode == 2 && hp == 8 && energy == 36);
        if (t == 405)
            CHECK(down == i && partner == !i && energy == (i ? 1 : 36));
        if (t == 445)
            CHECK(R(i, 0x60a8) > 0 && R(i, 0x60a8) < 45);
        if (t == 480)
            CHECK(!down && !partner && energy == (i ? 24 : 36));
        if (t == 725)
            CHECK(mode == 3 && hp == 10 && energy == 36);
        if (t == 1020)
            CHECK(mode == 4 && hp > 0 && hp <= 12);
        if (t == 1360)
            CHECK(mode == 4 && !hp && !down && !partner);
        if (t == 1780)
            CHECK(mode == 2 && down && partner && energy == 1);
        if (t == 1830)
            CHECK(!mode && hp == 8 && !down && !partner && energy == (i ? 175 : 163));
    }
}
