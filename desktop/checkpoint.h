#pragma once
#include "poses.h"
#include "world.h"

struct GBASIOLockstepDriver;
struct Checkpoint;

// Process-local snapshots. No native save data or external files are opened.
struct Checkpoint *capturePair(struct mCore *cores[2], uint32_t target,
                               const struct WorldStats *world, const struct PoseStats *poses);
bool restorePair(const struct Checkpoint *point, struct mCore *cores[2],
                 struct GBASIOLockstepDriver *nodes, bool blocked[2],
                 uint32_t *target, struct WorldStats *world, struct PoseStats *poses);
void discardPair(struct Checkpoint *point);
