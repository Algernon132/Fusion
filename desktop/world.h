#pragma once
#include <stdbool.h>
#include <stdint.h>
struct mCore;

// The visit stamp is shared with pose and encounter data. Route 0 is invalid.
enum { VISIT_LOADED = 1u << 24 };
static inline unsigned visitRoute(uint32_t token) { return (token >> 16) & 255; }

struct WorldStats {
    unsigned approvals, shotFrames[2], damageUpdates[2];
    uint32_t lastApproval;
};

void syncWorld(struct mCore *cores[2], struct WorldStats *stats, bool direct);
