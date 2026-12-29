#include "checkpoint.h"
#include <stdlib.h>
#include <mgba/core/core.h>
#include <mgba/core/serialize.h>
#include <mgba/internal/gba/serialize.h>
#include <mgba/internal/gba/sio/lockstep.h>
#include <mgba-util/audio-buffer.h>

struct Checkpoint {
    void *state[2];
    struct mStateExtdata extra[2];
    uint32_t target;
    struct WorldStats world;
    struct PoseStats poses;
};

void discardPair(struct Checkpoint *point) {
    if (!point) return;
    for (int i = 0; i < 2; ++i) {
        mStateExtdataDeinit(&point->extra[i]);
        free(point->state[i]);
    }
    free(point);
}

struct Checkpoint *capturePair(struct mCore *cores[2], uint32_t target,
                               const struct WorldStats *world, const struct PoseStats *poses) {
    struct Checkpoint *point = calloc(1, sizeof *point);
    if (!point) return NULL;
    point->target = target;
    point->world = *world;
    point->poses = *poses;
    for (int i = 0; i < 2; ++i) {
        struct mCore *c = cores[i];
        struct mStateExtdataItem sio;
        mStateExtdataInit(&point->extra[i]);
        point->state[i] = calloc(1, c->stateSize(c));
        if (!point->state[i] || !c->saveState(c, point->state[i]) ||
            !c->saveExtraState(c, &point->extra[i]) ||
            !mStateExtdataGet(&point->extra[i], EXTDATA_SUBSYSTEM_START + GBA_SUBSYSTEM_SIO_DRIVER, &sio) ||
            !sio.data || sio.size <= 4) {
            discardPair(point);
            return NULL;
        }
    }
    return point;
}

bool restorePair(const struct Checkpoint *point, struct mCore *cores[2],
                 struct GBASIOLockstepDriver *nodes, bool blocked[2],
                 uint32_t *target, struct WorldStats *world, struct PoseStats *poses) {
    // Core loads reset timing. Restore both drivers only after both resets.
    for (int i = 0; i < 2; ++i)
        if (!cores[i]->loadState(cores[i], point->state[i])) return false;
    for (int i = 0; i < 2; ++i) {
        if (!cores[i]->loadExtraState(cores[i], &point->extra[i])) return false;
        struct GBASIOLockstepPlayer *p = TableLookup(&nodes[i].coordinator->players, nodes[i].lockstepId);
        if (!p || p->playerId != i) return false;
        // mGBA 0.11 rebuilds the event pool as a linked list. Terminate
        // the restored queue where the remaining free entries start.
        p->buffer[MAX_LOCKSTEP_EVENTS - 1].next = NULL;
        if (p->queue && p->freeList) {
            if (p->freeList <= p->buffer || p->freeList >= p->buffer + MAX_LOCKSTEP_EVENTS) return false;
            p->freeList[-1].next = NULL;
        }
        blocked[i] = p->asleep;
        mAudioBufferClear(cores[i]->getAudioBuffer(cores[i]));
    }
    *target = point->target;
    *world = point->world;
    *poses = point->poses;
    return true;
}
