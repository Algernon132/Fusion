#include "poses.h"
#include <mgba/core/core.h>

// Each ARM core owns its outgoing slot. Only this coordinator writes the
// incoming payload, between scheduler steps while both CPUs are stopped.
enum { POSE_OUT = 0x030066e0, POSE_IN = 0x030066f0, STATE = 0x03006000 };
struct Pose {
    uint16_t x, y, motion, visit;
    uint32_t sequence;
};

static bool capture(struct mCore *c, struct Pose *p) {
    p->sequence = c->busRead32(c, POSE_OUT + 12);
    p->visit = c->busRead16(c, POSE_OUT + 10);
    p->x = c->busRead16(c, POSE_OUT);
    p->y = c->busRead16(c, POSE_OUT + 2);
    if (!p->sequence || p->x >= 4096 || p->y >= 4096 ||
        c->busRead16(c, STATE + 0x6d0) != p->visit ||
        c->busRead32(c, STATE + 0x6d4) || !c->busRead32(c, STATE + 0xd0) ||
        c->busRead16(c, 0x03000be0) != 2) return false;
    unsigned frame = c->busRead8(c, POSE_OUT + 5);
    unsigned aim = c->busRead8(c, POSE_OUT + 6);
    if (aim > 5) aim = 1;
    // Restrict native pose/frame combinations to the existing v6_motion set.
    // Unsupported poses retain the original standing fallback.
    switch (c->busRead8(c, POSE_OUT + 4)) {
    case 3: p->motion = 3 | ((frame <= 9 ? frame : 0) << 6); aim = 0; break;
    case 11: p->motion = 11 | ((frame & 7) << 6); aim = 1; break;
    case 4: case 10: p->motion = 4 | (2 << 6); aim = 1; break;
    case 7: p->motion = 7 | (1 << 6); aim = 1; break;
    case 13: p->motion = 13; aim = 0; break;
    case 14: p->motion = 14 | ((frame & 6) << 6); aim = 0; break;
    default: p->motion = 0; break;
    }
    if (c->busRead16(c, POSE_OUT + 8) & 32) p->x |= 0x1000;
    if (c->busRead8(c, POSE_OUT + 7) & 1) p->x |= 0x2000;
    p->y |= aim << 12;
    return true;
}

void syncPoses(struct mCore *cores[2], struct PoseStats *stats, bool enabled) {
    struct Pose pose[2];
    bool ready = enabled;
    for (int i = 0; i < 2; ++i) {
        struct mCore *c = cores[i];
        if (c->busRead32(c, STATE) != 0x434f4f50) {
            ready = false;
            continue;
        }
        uint32_t seen = c->busRead32(c, POSE_IN + 12);
        if (seen && seen != stats->observed[i]) stats->consumed++;
        stats->observed[i] = seen;
        c->busWrite32(c, POSE_IN + 8, 0);
        if (!capture(c, &pose[i]) || pose[i].sequence == stats->previous[i]) ready = false;
        stats->previous[i] = pose[i].sequence;
    }
    if (!ready || pose[0].visit != pose[1].visit ||
        cores[0]->busRead16(cores[0], 0x0300002c) != cores[1]->busRead16(cores[1], 0x0300002c))
        return;
    for (int i = 0; i < 2; ++i) {
        struct mCore *c = cores[i];
        struct Pose *peer = &pose[1-i];
        c->busWrite16(c, POSE_IN, peer->x);
        c->busWrite16(c, POSE_IN + 2, peer->y);
        c->busWrite16(c, POSE_IN + 4, peer->motion);
        c->busWrite16(c, POSE_IN + 6, peer->visit);
        c->busWrite32(c, POSE_IN + 8, peer->sequence);
        stats->published++;
    }
}
