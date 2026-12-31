// Exercise the coordinator with two small IWRAM fixtures, without game data.
#include "world.h"
#include <mgba/core/core.h>
#include <stdio.h>
#include <string.h>

static struct mCore pair[2];
static unsigned char mem[2][0x8000];

static uint32_t read8(struct mCore *c, uint32_t addr) {
    return mem[c - pair][addr & 0x7fff];
}
static uint32_t read16(struct mCore *c, uint32_t addr) {
    return read8(c, addr) | read8(c, addr + 1) << 8;
}
static uint32_t read32(struct mCore *c, uint32_t addr) {
    return read16(c, addr) | read16(c, addr + 2) << 16;
}
static void write8(struct mCore *c, uint32_t addr, uint8_t value) {
    mem[c - pair][addr & 0x7fff] = value;
}
static void write16(struct mCore *c, uint32_t addr, uint16_t value) {
    write8(c, addr, value);
    write8(c, addr + 1, value >> 8);
}
static void write32(struct mCore *c, uint32_t addr, uint32_t value) {
    write16(c, addr, value);
    write16(c, addr + 2, value >> 16);
}

#define CHECK(x) do { if (!(x)) { fprintf(stderr, "failed line %d\n", __LINE__); return 1; } } while (0)

int main(void) {
    struct mCore *cores[] = {pair, pair + 1};
    struct WorldStats stats = {0};
    for (int i = 0; i < 2; ++i) {
        pair[i].busRead8 = read8;
        pair[i].busRead16 = read16;
        pair[i].busRead32 = read32;
        pair[i].busWrite8 = write8;
        pair[i].busWrite16 = write16;
        pair[i].busWrite32 = write32;
    }
    for (int owner = 0; owner < 2; ++owner) {
        for (int n = 0; n < 5; ++n) {
            memset(mem, 0, sizeof mem);
            struct mCore *peer = cores[1 - owner];
            unsigned fan = 0x140 + 56 * n, parasite = 0x140 + 56 * (17 - n);
            for (int i = 0; i < 2; ++i) {
                write32(cores[i], 0x6000, 0x434f4f50);
                write16(cores[i], 0x2c, 0x401);
                write16(cores[i], 0xbe0, 2);
                write32(cores[i], 0x66d0, VISIT_LOADED | 86 << 16 | 53);
            }
            write16(cores[owner], 0x6ae, 1u << n);
            write16(peer, fan, 1);
            write8(peer, fan + 29, 44 + n);
            write16(peer, parasite, 1);
            write16(peer, parasite + 20, 10);
            write8(peer, parasite + 29, 43);
            write8(peer, parasite + 36, 2);
            write8(peer, parasite + 35, 24);
            syncWorld(cores, &stats, true);
            CHECK(read8(peer, parasite + 36) == 2);
            write8(peer, parasite + 35, n);
            write16(peer, 0x66d0, 52);
            syncWorld(cores, &stats, true);
            CHECK(read8(peer, parasite + 36) == 2);
            write16(peer, 0x66d0, 53);
            syncWorld(cores, &stats, false);
            CHECK(read8(peer, parasite + 36) == 2);
            syncWorld(cores, &stats, true);
            CHECK(read8(peer, parasite + 36) == 0x57 && !read16(peer, parasite + 20));
            CHECK(!read16(peer, 0x6ae)); // Only native code should set this.
            write8(peer, parasite + 36, 0x58);
            syncWorld(cores, &stats, true);
            CHECK(read8(peer, parasite + 36) == 0x58);
        }
    }
    // Both players hit the same target during one step. An unchanged
    // second observation must not count those hits again.
    memset(mem, 0, sizeof mem);
    for (int i = 0; i < 2; ++i) {
        write32(cores[i], 0x6000, 0x434f4f50);
        write16(cores[i], 0x2c, 0x401);
        write16(cores[i], 0xbe0, 2);
        write32(cores[i], 0x66d0, VISIT_LOADED | 86 << 16 | 54);
        unsigned fan = 0x140 + i*56, parasite = 0x140 + (4+i)*56;
        write16(cores[i], fan, 1);
        write8(cores[i], fan + 29, 44);
        write16(cores[i], parasite, 1);
        write16(cores[i], parasite + 20, 11);
        write8(cores[i], parasite + 29, 43);
        write8(cores[i], parasite + 35, i);
        write8(cores[i], parasite + 36, 2);
    }
    for (int pass = 0; pass < 2; ++pass) {
        syncWorld(cores, &stats, true);
        CHECK(stats.fan.remaining == 1);
        for (int i = 0; i < 2; ++i)
            CHECK(read16(cores[i], 0x140 + (4+i)*56 + 20) == 1);
    }
    puts("PASS stabilizer relay, both directions, five identities and stale visit rejection");
}
