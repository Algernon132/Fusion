// Controller inputs only, including the two optional shaft shortcuts.
#ifdef COOP_V14
enum { ROUTE_START = 380, ROUTE_END = 10200 };
#else
enum { ROUTE_START = 380, ROUTE_END = 4410 };
#endif

static unsigned routeKeys(int i) {
    if (frame < 490) return 0;
    if (frame < 1010) return i ? 0 : KEY(LEFT);
    if (frame < 1190) return i ? 0 : KEY(UP) | KEY(SELECT);
    if (frame < 1830) return i ? 0 : KEY(LEFT);
    if (frame < 2500) return frame % 12 < 4 ? KEY(A) : 0;
    if (frame < 2770) return i ? 0 : KEY(LEFT);
    if (frame < 2900) return i ? 0 : KEY(UP) | KEY(SELECT);
    if (frame < 3050) return i ? 0 : KEY(SELECT) | KEY(DOWN);
    if (frame < 3140) return 0;
    if (frame < 3261) return KEY(LEFT) | ((frame >= 3166 && frame < 3216) ? KEY(A) : 0);
    if (frame < 3296) return KEY(LEFT) | KEY(A);
    if (frame < 3306) return KEY(LEFT);
    if (frame < 3710) {
        if (!i) return 0;
        unsigned move = frame < 3403 ? KEY(LEFT) : frame < 3418 ? KEY(RIGHT) : KEY(DOWN);
        return move | (frame % 12 < 4 ? KEY(B) : 0);
    }
#ifdef COOP_V14
    // Return to Navigation after the guest's kill and read the full briefing.
    if (frame < 4020) return i ? 0 : KEY(RIGHT) | ((frame >= 3770 && frame < 3810) ? KEY(A) : 0);
    if (frame < 4090) return i ? 0 : KEY(SELECT) | KEY(UP);
    if (frame < 4270) return i ? 0 : KEY(SELECT) | KEY(DOWN);
    if (R(i, 0x2d) == 16 && NAV_STAGE(i) != 2) return frame % 12 < 4 ? KEY(A) : 0;
    if (i) return 0;
    if (frame < 8990) return R(i, 0x2d) == 16 ? KEY(RIGHT) : KEY(UP) | KEY(SELECT);
    if (frame < 9210) return KEY(RIGHT);
    if (frame < 9520) return KEY(LEFT);
    if (frame < 9770) return KEY(DOWN) | KEY(SELECT);
    if (frame < 9940) return KEY(RIGHT);
#else
    if (frame < 3780) return i ? 0 : KEY(L) | KEY(UP) | KEY(SELECT);
    if (frame >= 3900 && frame < 3940) return i ? KEY(LEFT) : KEY(RIGHT);
    if (frame >= 4180)
        return (i ? KEY(RIGHT) : KEY(LEFT)) | KEY(R) | (frame % 16 < 4 ? KEY(B) : 0);
#endif
    return 0;
}

