#include "world.h"
#include <mgba/core/core.h>

enum {
    BASE = 0x03006000, ROUTE = BASE + 0xec, XY = BASE + 0xf0, STAMP = BASE + 0xf4,
    NATIVE_ACTOR = 0x030001b0, LOCAL = BASE + 0x480, ACTOR = BASE + 0x680,
    DOOR = BASE + 0x694, BATCH = BASE + 0x698, DAMAGE = BASE + 0x69c,
    TOKEN = BASE + 0x6d0, WAITING = BASE + 0x6d4, RESET_SEEN = BASE + 0x6dc,
    EFFECTS = BASE + 0x700, LOCATION = 0x0300002c
};

// Stabilizers are identified by their native online bit. Slots can differ
// between games, so resolve the parasite through its local parent each time.
enum { ONLINE = 0x030006ae, SPRITES = 0x03000140, STRIDE = 56, PARASITE = 43,
       FIRST_FAN = 44, DYING_INIT = 0x57 };

static unsigned findParasite(struct mCore *to, unsigned *bit) {
    for (unsigned slot = 0; slot < 24; ++slot) {
        unsigned p = SPRITES + STRIDE * slot;
        if (!(to->busRead16(to, p) & 1) || to->busRead8(to, p + 29) != PARASITE ||
            (to->busRead8(to, p + 52) & 128)) continue;
        unsigned parent = to->busRead8(to, p + 35);
        if (parent >= 24) continue;
        unsigned fan = SPRITES + STRIDE * parent;
        unsigned id = to->busRead8(to, fan + 29);
        if (!(to->busRead16(to, fan) & 1) || id < FIRST_FAN || id >= FIRST_FAN + 5 ||
            (to->busRead8(to, fan + 52) & 128)) continue;
        unsigned pose = to->busRead8(to, p + 36);
        if (pose != 2 && pose != 24) continue;
        *bit = 1u << (id - FIRST_FAN);
        return p;
    }
    return 0;
}

static void setParasiteHP(struct mCore *c, unsigned p, unsigned hp) {
    c->busWrite16(c, p + 20, hp);
    // The native death handler owns the flag, animation and fog removal.
    if (!hp) c->busWrite8(c, p + 36, DYING_INIT);
}

// Return false while the two engines are committing an objective.
static bool syncFan(struct mCore *c[2], struct FanState *state, uint32_t visit) {
    unsigned mask[2], bit[2] = {0}, p[2];
    for (int i = 0; i < 2; ++i) {
        mask[i] = c[i]->busRead16(c[i], ONLINE) & 31;
        p[i] = findParasite(c[i], &bit[i]);
    }
    unsigned diff = mask[0] ^ mask[1];
    if (diff) {
        int peer = (mask[0] & diff) ? 1 : 0;
        if (p[peer] && bit[peer] == diff) setParasiteHP(c[peer], p[peer], 0);
        return false;
    }
    if (!p[0] || !p[1] || bit[0] != bit[1] || (mask[0] & bit[0])) return true;
    if (state->visit != visit || state->bit != bit[0])
        *state = (struct FanState){visit, bit[0], 21};
    unsigned hits = 0;
    for (int i = 0; i < 2; ++i) {
        unsigned hp = c[i]->busRead16(c[i], p[i] + 20);
        if (!hp || hp > state->remaining) return true;
        hits += state->remaining - hp;
    }
    if (hits) {
        state->remaining = hits >= state->remaining ? 0 : state->remaining - hits;
        for (int i = 0; i < 2; ++i) setParasiteHP(c[i], p[i], state->remaining);
    }
    return state->remaining != 0;
}

// Selection can cross the cable while the two games are in different rooms.
// Only the desktop coordinator may grant arrival, from a paired observation.
// Retain approval if one side consumes it one gameplay tick before the other.
static void doors(struct mCore *c[2], struct WorldStats *stats, uint32_t a, uint32_t b, bool same) {
    bool approve = same && (a & VISIT_LOADED) && a == b &&
        c[0]->busRead32(c[0], RESET_SEEN) && c[1]->busRead32(c[1], RESET_SEEN);
    if (approve && stats->lastApproval != a) {
        ++stats->approvals;
        stats->lastApproval = a;
    }
    c[0]->busWrite32(c[0], DOOR, approve ? b : b & ~VISIT_LOADED);
    c[1]->busWrite32(c[1], DOOR, approve ? a : a & ~VISIT_LOADED);
}

// Bit 31 selects direct reports. Bit 30 indicates a common source room.
// The guest still resolves and validates the exit in the native door table.
static void routeReports(struct mCore *c[2], uint32_t host, uint32_t guest, bool same, bool direct) {
    uint32_t status = 0x80000000u;
    if (direct) status |= 0x20000000u;
    // Reserve OBJ tiles for native messages during the fan restart.
    if (visitRoute(host) == 86 || visitRoute(host) == 89) {
        for (int i = 0; i < 2; ++i) {
            for (unsigned slot = 0; slot < 24; ++slot) {
                unsigned p = SPRITES + STRIDE * slot;
                if ((c[i]->busRead16(c[i], p) & 1) && c[i]->busRead8(c[i], p + 29) == 33 &&
                    !(c[i]->busRead8(c[i], p + 52) & 128)) status |= 0x08000000u;
            }
        }
        if (status & 0x08000000u) same = false;
    }
    uint32_t pending = c[0]->busRead32(c[0], BASE + 0xd4);
    bool selection = pending && pending == visitRoute(host) && !(host & VISIT_LOADED) &&
        c[0]->busRead32(c[0], WAITING) && !c[1]->busRead32(c[1], WAITING) &&
        (uint16_t)host == (uint16_t)(guest + 1);
    if (same && (host == guest || selection)) status |= 0x40000000u;
    if (direct && same && host == guest && (!host || (host & VISIT_LOADED))) status |= 0x10000000u;
    unsigned station = c[1]->busRead16(c[1], BASE + 0xe4);
    unsigned ready = (station >> 8) == 2 ? station & 255 : 0;
    if (visitRoute(host) == 24) {
        ready = 24;
        for (int i = 0; i < 2; ++i) {
            struct mCore *p = c[i];
            if (p->busRead8(p, 0x03000b87) < 10 || !(p->busRead8(p, 0x0300131c) & 64) ||
                (p->busRead16(p, NATIVE_ACTOR) & 1)) ready = 0;
            for (int slot = 0; slot < 24; ++slot) {
                unsigned actor = NATIVE_ACTOR - 112 + 56*slot;
                if ((p->busRead16(p, actor) & 1) && p->busRead8(p, actor + 29) == 33)
                    ready = 0;
            }
        }
    }
    c[0]->busWrite32(c[0], ROUTE, status | ready);
    c[1]->busWrite32(c[1], ROUTE, status | (selection ? pending : 0));
}

// Only validated live slot 2 encounters can drive the guest. The ARM consumer
// rechecks the visit and native actor before applying both axes together.
static void movement(struct mCore *c[2], unsigned id, uint16_t visit) {
    for (int i = 0; i < 2; ++i) {
        unsigned hp = c[i]->busRead16(c[i], NATIVE_ACTOR + 20);
        if (c[i]->busRead32(c[i], ACTOR) != id ||
            c[i]->busRead8(c[i], NATIVE_ACTOR + 29) != id ||
            !(c[i]->busRead16(c[i], NATIVE_ACTOR) & 1) ||
            !hp || hp > (id == 118 ? 4u : 150u)) return;
    }
    unsigned x = c[0]->busRead16(c[0], NATIVE_ACTOR + 4);
    unsigned y = c[0]->busRead16(c[0], NATIVE_ACTOR + 2);
    if (id == 118) {
        if (x < 256 || x > 1792 || y < 256 || y > 640) return;
    } else if (x < 2944 || x > 3904 || y < 1600 || y > 1984) return;
    c[1]->busWrite32(c[1], XY, x | (y << 16));
    c[1]->busWrite32(c[1], STAMP, ((uint32_t)visit << 16) | id);
}

static unsigned effects(struct mCore *from, struct mCore *to) {
    unsigned live = 0;
    for (unsigned slot = 0; slot < 16; ++slot) {
        uint32_t src = LOCAL + 16*slot, dst = EFFECTS + 16*slot;
        unsigned kind = from->busRead8(from, src + 4);
        unsigned dir = from->busRead8(from, src + 5);
        unsigned x = from->busRead16(from, src), y = from->busRead16(from, src + 2);
        if (!kind || kind > 4 || dir > 7 || x >= 4096 || y >= 0xb00) {
            to->busWrite32(to, dst + 12, 0);
            continue;
        }
        // Velocity affects the decorative trail only. The next batch replaces
        // coordinates rather than extrapolating a hit in the receiving game.
        int speed = kind == 4 ? 0 : kind == 3 ? 15 : 24;
        int dx = dir >= 6 ? 0 : dir >= 2 ? speed - speed/4 : speed;
        int dy = dir < 2 ? 0 : dir < 4 ? -dx : dir < 6 ? dx : dir == 6 ? -speed : speed;
        if (dir & 1) dx = -dx;
        unsigned age = from->busRead8(from, src + 9);
        to->busWrite32(to, dst, x);
        to->busWrite32(to, dst + 4, y);
        to->busWrite32(to, dst + 8, (uint16_t)dx | ((uint32_t)(uint16_t)dy << 16));
        to->busWrite32(to, dst + 12, (1 + (age & 7)) | (kind << 8) | (dir << 16));
        ++live;
    }
    to->busWrite32(to, BATCH, 1);
    return live;
}

// Morph Ball Core-X also appears before the reveal. Arm sharing only on
// the return from Arachnus, using the native shell linked to primary slot 2.
enum { CORE = 63, SHELL = 27, MOVING = 28, SEEKING = 92, WAITING_FOR_PICKUP = 94,
       ABSORBING = 95, SHELL_HP = 30, EVENT = 0x03000b87, SAMUS_CONTACT = 1 << 11 };

static unsigned shellSlot(struct mCore *c) {
    for (unsigned slot = 0; slot < 24; ++slot) {
        unsigned p = NATIVE_ACTOR + (slot * 56) - 112;
        if ((c->busRead16(c, p) & 1) && c->busRead8(c, p + 29) == SHELL &&
            c->busRead8(c, p + 35) == 2 && c->busRead8(c, p + 36) == 2) return p;
    }
    return 0;
}

static void coreX(struct mCore *c[2], struct ShellState *s, uint32_t token) {
    if (s->visit != token) *s = (struct ShellState){.visit = token, .remaining = SHELL_HP};
    unsigned shell[2] = {0}, hp[2] = {0}, pose[2];
    for (int i = 0; i < 2; ++i) {
        struct mCore *p = c[i];
        if (p->busRead32(p, ACTOR) != 58) return;
        unsigned event = p->busRead8(p, EVENT);
        if (event == 10) {
            s->collected = true;
            pose[i] = ABSORBING;
            continue;
        }
        if (event != 9 || !(p->busRead16(p, NATIVE_ACTOR) & 1) ||
            p->busRead8(p, NATIVE_ACTOR + 29) != CORE) return;
        pose[i] = p->busRead8(p, NATIVE_ACTOR + 36);
        if (pose[i] == MOVING) {
            shell[i] = shellSlot(p);
            if (!shell[i]) return;
            hp[i] = p->busRead16(p, shell[i] + 20);
            if (hp[i] > s->remaining) return;
        } else if (pose[i] < SEEKING || pose[i] > ABSORBING) return;
    }
    if (shell[0] && shell[1]) {
        unsigned x = c[0]->busRead16(c[0], NATIVE_ACTOR + 4);
        unsigned y = c[0]->busRead16(c[0], NATIVE_ACTOR + 2);
        if (x >= 2944 && x <= 3968 && y >= 1472 && y <= 2112) {
            for (int i = 0; i < 2; ++i) {
                unsigned actor = i ? shell[1] : NATIVE_ACTOR;
                c[1]->busWrite16(c[1], actor + 4, x);
                c[1]->busWrite16(c[1], actor + 2, y);
            }
        }
    }
    // Each game has already applied its own hits. Count only decreases
    // since the last joint write. The engine handles the zero-HP transition.
    unsigned hits = 0;
    for (int i = 0; i < 2; ++i) {
        unsigned delta = s->remaining - hp[i];
        s->damage[i] += delta;
        hits += delta;
    }
    s->remaining = hits >= s->remaining ? 0 : s->remaining - hits;
    for (int i = 0; i < 2; ++i) {
        struct mCore *p = c[i];
        if (shell[i] && hp[i] != s->remaining)
            p->busWrite16(p, shell[i] + 20, s->remaining);
        // Relay the native pickup only after one side advanced the event.
        // Leave equipment, refill, message and event writes to the game.
        if (s->collected && pose[i] == WAITING_FOR_PICKUP)
            p->busWrite16(p, NATIVE_ACTOR, p->busRead16(p, NATIVE_ACTOR) | SAMUS_CONTACT);
    }
}

void syncWorld(struct mCore *c[2], struct WorldStats *stats, bool direct) {
    bool active = true;
    for (int i = 0; i < 2; ++i) {
        if (c[i]->busRead32(c[i], BASE) != 0x434f4f50) {
            active = false;
            continue;
        }
        c[i]->busWrite32(c[i], ROUTE, 0);
        c[i]->busWrite32(c[i], STAMP, 0);
        c[i]->busWrite32(c[i], DOOR, 0);
        c[i]->busWrite32(c[i], BATCH, 0);
        c[i]->busWrite32(c[i], DAMAGE, 0);
    }
    if (!active) return;
    uint32_t a = c[0]->busRead32(c[0], TOKEN), b = c[1]->busRead32(c[1], TOKEN);
    unsigned location = c[0]->busRead16(c[0], LOCATION);
    bool same = location == c[1]->busRead16(c[1], LOCATION);
    doors(c, stats, a, b, same);
    if (direct && same && (location & 255) == 1 && a == b && (a & VISIT_LOADED) &&
        !c[0]->busRead32(c[0], WAITING) && !c[1]->busRead32(c[1], WAITING) &&
        c[0]->busRead16(c[0], 0x03000be0) == 2 && c[1]->busRead16(c[1], 0x03000be0) == 2 &&
        !syncFan(c, &stats->fan, a)) {
        routeReports(c, a, b, false, direct);
        return;
    }
    routeReports(c, a, b, same, direct);
    if (!direct || !same || a != b || (a && !(a & VISIT_LOADED))) return;
    for (int i = 0; i < 2; ++i)
        if (c[i]->busRead32(c[i], WAITING) || !c[i]->busRead32(c[i], BASE + 0xd0) ||
            c[i]->busRead16(c[i], 0x03000be0) != 2) return;
    unsigned id = location == (71u << 8) ? 118 : location == (38u << 8) ? 58 : 0;
    if (location == (38u << 8) && visitRoute(a) == 24) coreX(c, &stats->shell, a);
    if (id) movement(c, id, a);
    for (int i = 0; i < 2; ++i) {
        struct mCore *from = c[i], *to = c[1-i];
        if (effects(from, to)) ++stats->shotFrames[i];
        if (!id || from->busRead32(from, ACTOR) != id || to->busRead32(to, ACTOR) != id) continue;
        unsigned total = from->busRead32(from, ACTOR + 8);
        if (total <= to->busRead32(to, ACTOR + 12) || total > (id == 118 ? 4u : 150u)) continue;
        to->busWrite32(to, DAMAGE, ((uint32_t)a << 16) | (id << 8) | total);
        ++stats->damageUpdates[i];
    }
}
