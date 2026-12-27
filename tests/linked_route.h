// Controller-only round trip. Let the common harness check menu and saves.
enum {
    ROUTE_START = 380,
#ifdef COOP_V12
    ROUTE_END = 4700
#else
    ROUTE_END = 2350
#endif
};

static unsigned routeKeys(int i) {
    if (frame >= 514 + i * 20 && frame < 518 + i * 20)
        return KEY(LEFT) | KEY(B);
    if (frame >= 490 && frame < 680)
        return i ? (frame < 566 ? KEY(LEFT) : 0) : KEY(LEFT);
    if (frame >= 705 && frame < 910)
        return i ? (frame < 785 ? KEY(LEFT) : 0) : KEY(LEFT);
    if (frame >= 1010 && frame < 1045)
        return i ? 0 : KEY(LEFT);
    if (frame >= 1050 && frame < 1095)
        return i ? 0 : KEY(A) | KEY(RIGHT);
    if (frame >= 1140 && frame < 1150)
        return i ? 0 : KEY(UP) | KEY(SELECT);
#ifdef COOP_V12
    if (frame >= 1290 && frame < 1490)
        return i && frame >= 1360 ? 0 : KEY(LEFT);
    if (frame >= 1570 && frame < 1680)
        return i ? 0 : KEY(LEFT);
    // P1 attempts to leave while P2 is still reading the briefing.
    if (frame >= 1900 + i * 360 && frame < (i ? 2680 : 2320) && frame % 12 < 4)
        return KEY(A);
    if (frame >= 2350 && frame < 2840)
        return i ? 0 : KEY(LEFT);
    if ((frame >= 2910 && frame < 3030) || (frame >= 3140 && frame < 3370) ||
        (frame >= 3430 && frame < 3600) || (frame >= 3700 && frame < 3810) ||
        (frame >= 4200 && frame < 4400))
        return i ? 0 : KEY(RIGHT);
    if (frame >= 4030 && frame < 4060)
        return i ? 0 : KEY(DOWN) | KEY(SELECT);
    if (frame >= 4520 && frame < 4620)
        return i && frame >= 4590 ? 0 : KEY(RIGHT);
#else
    if (frame >= 1290 && frame < 1400)
        return i ? (frame < 1360 ? KEY(LEFT) : 0) : KEY(LEFT);
    if (frame >= 1420 && frame < 1580)
        return i ? 0 : KEY(RIGHT);
    if (frame >= 1710 && frame < 1720)
        return i ? 0 : KEY(DOWN) | KEY(SELECT);
    if (frame >= 1850 && frame < 2050)
        return i ? (frame < 1950 ? KEY(RIGHT) : 0) : KEY(RIGHT);
    if (frame >= 2150 && frame < 2260)
        return i && frame >= 2235 ? 0 : KEY(RIGHT);
#endif
    return 0;
}

static void checkRoute(void) {
#ifdef COOP_V11
    // Check the native beam object on the receiving side of each volley.
    static unsigned seen;
    if (frame >= 516 && frame < 562) {
        int i = frame < 535;
        if (R(i, 0x658c) && H(i, 0x6588) == (uint16_t)-36) {
            for (int j = 0; j < R(i, 0x11ee); ++j) {
                int obj = 0xde8 + j * 8;
                int tile = H(i, obj + 4);
                if ((tile == 0x2880 || tile == 0x28a0) &&
                    (H(i, obj) >> 14) == 1 && (H(i, obj + 2) & 511) < 240)
                    seen |= 1u << i;
            }
        }
    }
    if (frame == 570)
        CHECK(seen == 3);
#endif
    int room;
    switch (frame) {
#ifdef COOP_V12
    case 470: case 4670: room = 0; break;
    case 810: case 4270: room = 3; break;
    case 1010: case 3930: room = 6; break;
    case 1595: case 3345: room = 18; break;
    case 2870: room = 20; break;
    case 3180: room = 16; break;
    case 3560: room = 7; break;
    case 2100:
        for (int i = 0; i < 2; ++i) {
            CHECK(R(i, 0x2d) == 16 && R(i, 0x60e4) == 1);
            CHECK(R(i, 0x1245) == 54 && !R(i, 0x60d0));
        }
        return;
    case 2480:
        CHECK(R(0, 0x2d) == 16 && R(1, 0x2d) == 16);
        CHECK(R(0, 0x60e4) == 2 && R(1, 0x60e4) == 1);
        CHECK(H(0, 0x125a) <= 272 && !R(0, 0x60d4));
        return;
#else
    case 470: case 2300: room = 0; break;
    case 810: case 1930: room = 3; break;
    case 1010: case 1700: room = 6; break;
#endif
    case 1370: room = 7; break;
    default: return;
    }
    for (int i = 0; i < 2; ++i) {
#ifdef COOP_V11
        CHECK(H(i, 0x1310) == 99 && H(i, 0x1312) == 99);
        // Clean ROM reserves 10 missiles but has no launcher at boot.
        CHECK(H(i, 0x1314) == 10 && H(i, 0x1316) == 10);
        CHECK(!H(i, 0x131a) && !R(i, 0x131c));
#endif
#ifdef COOP_V12
        if (frame >= 2870)
            CHECK(R(i, 0x60e4) == 2);
#endif
        CHECK(R(i, 0x2c) == 0 && R(i, 0x2d) == room);
        CHECK(R(i, 0x600c) && R(i, 0x6040) && R(i, 0x60d0));
        if (room == 6)
            CHECK(frame == 1010 ? H(i, 0x125c) > 2304 : H(i, 0x125c) < 640);
    }
    CHECK(H(0, 0x125a) != H(1, 0x125a));
}
