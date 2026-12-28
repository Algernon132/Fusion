#pragma once
#include <stdbool.h>
#include <stdint.h>
struct mCore;

struct WorldStats {
    unsigned approvals, shotFrames[2], damageUpdates[2];
    uint16_t lastApproval;
};

void syncWorld(struct mCore *cores[2], struct WorldStats *stats, bool direct);
