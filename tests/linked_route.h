// Controller-only round trip. Let the common harness check menu and saves.
enum { ROUTE_START = 380, ROUTE_END = 2350 };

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
    return 0;
}

static void checkRoute(void) {
    int room;
    switch (frame) {
    case 470: case 2300: room = 0; break;
    case 810: case 1930: room = 3; break;
    case 1010: case 1700: room = 6; break;
    case 1370: room = 7; break;
    default: return;
    }
    for (int i = 0; i < 2; ++i) {
        CHECK(R(i, 0x2c) == 0 && R(i, 0x2d) == room);
        CHECK(R(i, 0x600c) && R(i, 0x6040) && R(i, 0x60d0));
        if (room == 6)
            CHECK(frame == 1010 ? H(i, 0x125c) > 2304 : H(i, 0x125c) < 640);
    }
    CHECK(H(0, 0x125a) != H(1, 0x125a));
}
