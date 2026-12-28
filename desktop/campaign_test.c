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
    printf("host beam frames %u\n", rendered);
    endSession();
    printf("PASS %u arrivals, %u guest shot frames, %u guest damage publications\n",
            world.approvals, world.shotFrames[1], world.damageUpdates[1]);
    return 0;
}
