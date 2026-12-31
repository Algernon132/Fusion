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

// Start from both players on the western ledge of Sector 1 room 0.
// Approach the exposed face via room 5. Only the guest fires.
static int firstFan(void) {
    for (int step = 0; step < 3990; ++step) {
        unsigned h = 0, g = 0;
        if (step < 330) h = KEY(SELECT) | KEY(RIGHT);
        if (step >= 460 && step < 510) h = KEY(SELECT) | KEY(LEFT);
        if (step >= 650 && step < 717) g = KEY(LEFT);
        if (step >= 878 && step < 1530) {
            int jump = (step - 878) % 256;
            g = KEY(R) | (jump < 29 ? KEY(A) : 0) | (jump >= 12 && jump < 15 ? KEY(B) : 0);
        }
        if (step >= 1650 && step < 1950 && step % 15 < 3) h = g = KEY(A);
        if (step >= 2000 && step < 2450 && room(0) != 32) h = KEY(SELECT) | KEY(RIGHT);
        if (step >= 2630 && step < 3400 && room(0) != 4) h = KEY(SELECT) | KEY(LEFT);
        if (step >= 3560 && room(0) != 0) h = KEY(SELECT) | KEY(LEFT);
        REQUIRE(advanceSession(h, g) && !pairKnockedOut());
        if (step == 1000 || step == 1250) {
            for (int i = 0; i < 2; ++i)
                REQUIRE(R(i, 0x140 + 4*56 + 20) == (step == 1000 ? 11 : 1));
        }
        if (step == 1900 || step == 2550 || step == 3250 || step == 3989) {
            REQUIRE(paired() && arrived());
            for (int i = 0; i < 2; ++i) {
                struct PlaytestInfo info = playtestInfo(i);
                REQUIRE(info.area == 1 && info.stabilizers == 1 && info.event == 14);
                REQUIRE(info.room == (step == 2550 ? 32 : step == 3989 ? 0 : 4));
                if (info.room == 4) {
                    REQUIRE(R(i, 0x140 + 56 + 29) == 44 && !R(i, 0x140 + 56 + 20));
                    REQUIRE(R(i, 0x140 + 56 + 36) == 2);
                }
            }
        }
    }
    puts("PASS guest missiles, native fan restart, second fan room and persistent return");
    return 0;
}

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
            (R(0, 0x66d3) & 1) && (R(1, 0x66d3) & 1)) {
            struct mCore *guest = cores[1];
            unsigned visit = guest->busRead16(guest, 0x030066d0);
            guest->busWrite16(guest, 0x030066d0, visit - 1);
            syncWorld(cores, &world, true);
            REQUIRE(!(R(0, 0x6697) & 1) && !(R(1, 0x6697) & 1));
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
    REQUIRE(R(1, 0x60fc) == 11); // Door coordination stays direct even in cable mode.
    REQUIRE(cores[1]->busRead32(cores[1], 0x030060f8) >= 250);
    setDirect(true);
    bool download = false, outage = false;
    for (; frame < 15650; ++frame) {
        unsigned h = 0, g = 0;
        int r = room(0);
        int station = r == 16 ? 6 : r == 9 ? 17 : r == 32 ? 31 : 0;
        if (r == 74 && arrived()) REQUIRE(R(0, 0x66d2) == 74 && R(1, 0x66d2) == 74);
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
    REQUIRE(world.approvals == 27 && R(1, 0x60fc) == 27);
    for (int i = 0; i < 2; ++i) {
        REQUIRE(R(i, 0x6680) == 58 && R(i, 0x1314) < 10);
        REQUIRE(room(i) == 38 && R(i, 0x66d2) == 24);
        REQUIRE(R(i, 0xb87) == 9 && (R(i, 0x131b) & 1));
    }
    REQUIRE(roomPoint && lastRoomToken == world.lastApproval);
    // Reuse the paired arrival. Let one player fall, then try a different
    // approach without replaying any rooms or injecting damage.
    for (int tick = 0; tick < 250 && !pairKnockedOut(); ++tick)
        REQUIRE(advanceSession(0, 0));
    REQUIRE(pairKnockedOut() && retryPair(false));
    REQUIRE(arrived() && paired() && room(0) == 38 && room(1) == 38);
    REQUIRE(R(0, 0x1314) == 10 && R(1, 0x1314) == 10);
    unsigned reads = poseCount();
    // Align with the falling reveal landing, independent of checkpoint timing.
    int wait = 0;
    while (cores[0]->busRead16(cores[0], 0x0300125c) < 1604 && wait++ < 10)
        REQUIRE(advanceSession(0, 0));
    bool guestPickup = false;
    for (int t = 0; t < 10100; ++t, ++frame) {
        unsigned h = 0, g = 0;
        int r = room(0);
        if (t >= 30 && t < 72) h = g = KEY(RIGHT);
        if (t >= 72 && t < 78) h = g = KEY(LEFT);
        if (t >= 396 && t < 492)
            h = g = KEY(R) | ((t - 396) % 12 < 2 ? KEY(B) : 0);
        if (t == 621 || t == 622) h = g = KEY(R) | KEY(B);
        if (t == 860 || t == 861) h = g = KEY(LEFT);
        if (t == 877 || t == 878) g = KEY(R) | KEY(B);
        if (t >= 995 && t < 1045) g = KEY(A);
        if (t >= 1200 && t < 1650 && t % 15 < 4) h = g = KEY(A);
        if (t >= 1700 && R(0, 0x2c) == 1) {
            if (t > 9000) h = KEY(SELECT) | (r == 41 ? KEY(UP) : KEY(LEFT));
            else if (t == 8690 || t == 8705) h = g = KEY(DOWN);
            else if (t == 8850) h = g = KEY(UP);
            else if (t >= 6100) {
                if (r == 2 && (R(0, 0x60e4) != 81 || NAV_STAGE(0) != 2 || NAV_STAGE(1) != 2))
                    h = g = t % 12 < 4 ? KEY(A) : 0;
                else if (r != 0) h = KEY(SELECT) | KEY(RIGHT);
            }
        } else if (t >= 1700 && t < 9000) {
            if (r == 28 || r == 19 || r == 34) h = KEY(SELECT) | KEY(DOWN);
            else if (r == 20) h = KEY(SELECT) | KEY(UP);
            else if (r == 21 && R(0, 0xb87) < 11) h = KEY(SELECT) | KEY(RIGHT);
            else if ((r == 9 || r == 16) && (R(0, 0x60e4) != (r == 9 ? 17 : 6) ||
                     NAV_STAGE(0) != 2 || NAV_STAGE(1) != 2)) h = g = t % 12 < 4 ? KEY(A) : 0;
            else h = KEY(SELECT) | KEY(LEFT);
        }
        REQUIRE(advanceSession(h, g));
        REQUIRE(!pairKnockedOut());
        if (t == 590) {
            REQUIRE(poseCount() > reads + 100);
            for (int i = 0; i < 2; ++i) {
                REQUIRE(R(i, 0x6688) && R(i, 0x668c));
                REQUIRE(R(i, 0x6688) + R(i, 0x668c) >= 150);
                REQUIRE(R(i, 0x1cd) == 63);
            }
        }
        if (R(1, 0xb87) == 10 && R(0, 0xb87) == 9) guestPickup = true;
        if (t == 1660) {
            REQUIRE(guestPickup && world.shell.collected && !world.shell.remaining);
            REQUIRE(world.shell.damage[0] && world.shell.damage[1]);
            for (int i = 0; i < 2; ++i) {
                REQUIRE(R(i, 0xb87) == 10 && (R(i, 0x131c) & 64));
                REQUIRE(R(i, 0x1310) == 99 && R(i, 0x1314) == 10);
            }
        }
        if (t == 8600) reads = poseCount();
        // A live link alone does not guarantee that the partner was drawn.
        if (t == 8640) {
            for (int i = 0; i < 2; ++i) {
                unsigned pixels = 0;
                for (int j = 0; j < WIDTH * HEIGHT; ++j)
                    if ((video[i][j] & 0xffffff) == 0x841884) ++pixels;
                REQUIRE(pixels > 20);
            }
        }
        if (t == 8640) REQUIRE(!firstFan());
        if (t == 8800) {
            REQUIRE(arrived() && paired() && poseCount() > reads + 100);
            for (int i = 0; i < 2; ++i) {
                REQUIRE(R(i, 0x2c) == 1 && room(i) == 0 && R(i, 0xb87) == 14);
                REQUIRE(R(i, 0x1245) == 13); // Both actually curled up.
            }
        }
    }
    REQUIRE(arrived() && paired() && retryPair(false) && retryCount() == 2);
    for (int tick = 0; tick < 180; ++tick) REQUIRE(advanceSession(0, 0));
    REQUIRE(arrived() && paired());
    for (int i = 0; i < 2; ++i) {
        REQUIRE(!R(i, 0x2c) && room(i) == 28 && R(i, 0xb87) == 14);
        REQUIRE(cores[i]->busRead16(cores[i], 0x0300125c) == 639);
    }
    printf("PASS knockout retry, shared Core-X, guest pickup, Sector 1 Morph Ball and lift return\n");
    printf("host beam frames %u\n", rendered);
    endSession();
    printf("PASS %u arrivals, %u guest shot frames, %u guest damage publications\n",
            world.approvals, world.shotFrames[1], world.damageUpdates[1]);
    return 0;
}
