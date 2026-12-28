#pragma once
#include <stdbool.h>
#include <stdint.h>
struct mCore;

struct PoseStats {
    uint32_t published, consumed;
    uint32_t previous[2];
    uint32_t observed[2];
};

void syncPoses(struct mCore *cores[2], struct PoseStats *stats, bool enabled);
