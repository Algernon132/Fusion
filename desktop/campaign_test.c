// Test-only access to core memory, no additional entry points in the app.
#include "session.c"
#define COOP_V14
#define R(i, a) byteAt(i, a)
#define NAV_STAGE(i) R(i, 0x60e5)
static int frame;
#include "../tests/route_keys.h"

#define REQUIRE(condition) do { if (!(condition)) { \
    fprintf(stderr, "frame %d failed: %s\n", frame, #condition); return 1; \
} } while (0)

int main(int argc, char **argv) {
    REQUIRE(argc == 2);
    FILE *file = fopen(argv[1], "rb");
    REQUIRE(!startSession(file));
    fclose(file);
    unsigned rendered = 0;
    bool delayed = false;
    for (frame = 0; frame < 4850; ++frame) {
        if (frame == 3710) setDirect(false);
        // Withhold the guest reset witness for one tick on the first crossing.
        // Also check that a loaded token from a previous visit cannot release it.
        if (!delayed && R(0, 0x66d4) && R(1, 0x66d4) &&
            (R(0, 0x66d0) & 32) && (R(1, 0x66d0) & 32)) {
            struct mCore *guest = cores[1];
            unsigned visit = guest->busRead16(guest, 0x030066d0);
            guest->busWrite16(guest, 0x030066d0, visit - 64);
            syncWorld(cores, &world, true);
            REQUIRE(!(R(0, 0x6694) & 32) && !(R(1, 0x6694) & 32));
            guest->busWrite16(guest, 0x030066d0, visit);
            guest->busWrite32(guest, 0x030066dc, 0);
            REQUIRE(advanceSession(0, 0));
            REQUIRE(R(0, 0x66d4) && R(1, 0x66d4) && !world.approvals);
            guest->busWrite32(guest, 0x030066dc, 1);
            delayed = true;
        }
        REQUIRE(advanceSession(routeKeys(0), routeKeys(1)));
        if (frame >= 3310 && frame < 3710) {
            // The host never fires. Look for the peer's Power Beam in shadow OAM.
            for (unsigned j = 0; j < R(0, 0x11ee) && j < 128; ++j) {
                unsigned tile = cores[0]->busRead16(cores[0], 0x03000dec + 8*j);
                if (tile == 0x2880 || tile == 0x28a0) { ++rendered; break; }
            }
        }
        if (frame == 3799) {
            for (unsigned j = 0; j < 16; ++j) REQUIRE(!R(0, 0x658c + 16*j));
            REQUIRE(rendered > 10);
        }
        int16_t audio[4096];
        takeAudio(audio, 2048);
        if (frame == 2440 || frame == 3120) {
            REQUIRE(paired() && arrived());
            for (int i = 0; i < 2; ++i) {
                REQUIRE(room(i) == (frame == 2440 ? 16 : 71));
                REQUIRE(NAV_STAGE(i) == 2);
            }
        }
        if (frame == 3705) {
            REQUIRE(world.approvals == 8);
            REQUIRE(world.shotFrames[1] && world.damageUpdates[1]);
            for (int i = 0; i < 2; ++i) {
                REQUIRE(R(i, 0xb87) == 2);
                REQUIRE(R(i, 0x6688) == (i ? 4 : 0));
                REQUIRE(R(i, 0x668c) == (i ? 0 : 4));
            }
        }
    }
    REQUIRE(delayed && world.approvals == 11 && arrived());
    REQUIRE(room(0) == 16 && room(1) == 16);
    REQUIRE(R(0, 0xb87) == 3 && R(1, 0xb87) == 3);
    REQUIRE(R(1, 0x60fc) == 8); // The three return crossings used cable reports.
    REQUIRE(cores[1]->busRead32(cores[1], 0x030060f8) >= 250);
    setDirect(true);
    bool download = false, outage = false;
    for (; frame < 15650; ++frame) {
        unsigned h = 0, g = 0;
        int r = room(0);
        int station = r == 16 ? 6 : r == 9 ? 17 : r == 32 ? 31 : 0;
        if (station && (R(0, 0x60e4) != station || NAV_STAGE(0) != 2 || NAV_STAGE(1) != 2)) {
            h = g = frame % 12 < 4 ? KEY(A) : 0;
        } else if (r == 16) {
            h = KEY(RIGHT);
        } else if (r == 18 || r == 70 || r == 33 || r == 21 || r == 9) {
            h = KEY(SELECT) | KEY(RIGHT);
        } else if (r == 12 || r == 61) {
            h = KEY(SELECT) | KEY(UP);
        } else if (r == 60 || r == 13 || (r == 32 && !download)) {
            h = KEY(SELECT) | KEY(LEFT);
        } else if (r == 39) {
            // Approach on foot. P1 tries to exit while P2 stays at the terminal.
            if (frame < 12000) {
                h = positionX(0) > 490 ? KEY(LEFT) : 0;
                g = positionX(1) > 490 ? KEY(LEFT) : 0;
            } else {
                unsigned confirm = frame % 12 < 4 ? KEY(A) : 0;
                h = frame < 12500 ? confirm : KEY(RIGHT);
                if (frame >= 12900) h |= KEY(SELECT);
                g = frame < 12500 ? 0 : frame < 12900 ? confirm : frame < 13000 ? 0 : KEY(RIGHT);
            }
            if (frame == 12990) {
                REQUIRE(arrived() && world.approvals == 22 && room(1) == 39);
                REQUIRE(NAV_STAGE(0) == 2 && NAV_STAGE(1) == 0);
                for (int i = 0; i < 2; ++i) {
                    REQUIRE(R(i, 0xb87) == 7 && (R(i, 0x131b) & 1));
                    REQUIRE(R(i, 0x1314) == 10 && R(i, 0x1316) == 10);
                }
                download = true;
            }
        } else if (r == 32 || r == 74 || r == 10) {
            if (r == 74 && arrived() && room(1) == 74) outage = true;
            h = KEY(SELECT) | KEY(RIGHT);
        } else if (r == 38 && frame >= 15200 && frame < 15218) {
            h = g = KEY(RIGHT);
        } else if (r == 38 && frame >= 15535) {
            h = KEY(R) | (frame % 19 < 4 ? KEY(B) : 0);
            g = KEY(R) | (frame % 20 < 4 ? KEY(B) : 0);
        } else if (r == 35) {
            h = KEY(SELECT) | KEY(DOWN);
        }
        REQUIRE(advanceSession(h, g));
        int16_t audio[4096];
        takeAudio(audio, 2048);
    }
    REQUIRE(cores[1]->busRead32(cores[1], 0x030060f8) > 450);
    REQUIRE(download && outage && arrived() && paired());
    REQUIRE(world.approvals == 27 && R(1, 0x60fc) == 24);
    for (int i = 0; i < 2; ++i) {
        REQUIRE(R(i, 0x6680) == 58 && R(i, 0x1314) < 10);
        REQUIRE(room(i) == 38 && (R(i, 0x66d0) & 31) == 24);
        REQUIRE(R(i, 0xb87) == 9 && (R(i, 0x131b) & 1));
    }
    printf("host beam frames %u\n", rendered);
    endSession();
    printf("PASS %u arrivals, %u guest shot frames, %u guest damage publications\n",
            world.approvals, world.shotFrames[1], world.damageUpdates[1]);
    return 0;
}
