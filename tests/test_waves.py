"""Focused v9 arena tests against the assembled ARM code."""
import hashlib
import unittest

from build import BASE_SIZE, make_ips, patch_records
from test_combat import HP, NATIVE, SELECT, draw
from test_coop_v5 import Cable, Endpoint, IO, SAMUS, STATE, runtime
from test_sentinel import V8, CLOCK, ENERGY, MODE

V9 = runtime(9)
DOWN = STATE + 0xA0
PARTNER = STATE + 0xA4
RESCUE = STATE + 0xA8
STATUS = STATE + 0xB4


def status(epoch, mode, value, down=False):
    data = (down << 9) | (mode << 6) | (epoch << 4) | value
    check = 0
    for shift in range(0, 10, 2):
        check ^= data >> shift & 3
    return 0x7000 | check << 10 | data


class WaveTests(unittest.TestCase):
    def setUp(self):
        self.link = Cable(V9)
        self.h, self.g = self.link.host, self.link.guest
        for _ in range(16):
            self.link.tick()
        for peer, hp in [(self.h, 163), (self.g, 175)]:
            peer.set16(ENERGY, hp)
            peer.set16(SAMUS + 0x18, 1343)
        self.start(256)

    def step(self, frames):
        for _ in range(frames):
            self.link.tick()
            draw(self.h)
            draw(self.g)

    def start(self, shoulder):
        self.h.set16(SELECT - 4, shoulder)
        self.h.set16(SELECT, 4)
        draw(self.h)
        self.h.set16(SELECT, 0)
        self.step(15)

    def send(self, peer, word):
        peer.set16(IO + (0x120 if peer.role else 0x122), word)
        peer.poll(True, True)

    def test_earlier_release_and_v9_layout(self):
        digest = hashlib.sha256(make_ips(patch_records(8))).hexdigest()
        self.assertEqual(digest, "8ce9797693e29a2c804fc9e64b8b6845645ca567dd9d858708b26f59bf19e78e")
        end = 0
        for offset, data in sorted(patch_records(9)):
            self.assertGreaterEqual(offset, end)
            end = offset + len(data)
            self.assertLessEqual(end, BASE_SIZE)

    def test_v8_peer_is_incompatible(self):
        link = Cable(V9)
        link.guest = Endpoint(1, V8)
        for _ in range(12):
            link.tick()
        self.assertEqual((link.host.session_state, link.guest.session_state), (5, 5))

    def test_invalid_status_and_duplicate_guest_damage(self):
        for bit in range(12):
            self.send(self.h, status(1, 2, 3, True) ^ (1 << bit))
        for word in [status(1, 2, 9, True), status(0, 2, 1, True), status(1, 3, 1, True)]:
            self.send(self.h, word)
        self.assertEqual((self.h.get32(HP), self.h.get32(PARTNER)), (8, 0))
        for _ in range(2):
            self.send(self.h, status(1, 2, 3, True))
        self.assertEqual((self.h.get32(HP), self.h.get32(PARTNER)), (5, 1))

    def test_progression_and_score_limit(self):
        for mode, hp in [(2, 8), (3, 10), (4, 12)]:
            for p in (self.h, self.g):
                self.assertEqual((p.get32(MODE), p.get32(HP)), (mode, hp))
            self.h.set16(ENERGY, 30)
            self.h.set32(HP, 0)
            self.h.set32(STATE + 0x6C, 0)
            self.step(90)
            if mode < 4:
                self.assertEqual(self.h.get16(ENERGY), 36)
        for p in (self.h, self.g):
            self.assertEqual((p.get32(MODE), p.get32(HP)), (4, 0))

    def test_no_rescue_from_stale_status_or_distant_partner(self):
        self.h.set32(DOWN, 1)
        self.h.set16(ENERGY, 1)
        self.step(50)
        self.assertEqual(self.h.get32(RESCUE), 0)
        self.g.set16(SAMUS + 0x16, 1016)
        self.step(25)
        self.assertGreater(self.h.get32(RESCUE), 0)
        self.h.set32(STATUS, 0)
        draw(self.h)
        self.assertEqual(self.h.get32(RESCUE), 0)
        self.step(80)
        self.assertEqual((self.h.get32(DOWN), self.h.get16(ENERGY)), (0, 24))
        self.assertEqual(self.g.get32(PARTNER), 0)

    def test_team_ko_and_return_to_practice(self):
        self.step(390)
        for p in (self.h, self.g):
            self.assertEqual((p.get32(DOWN), p.get32(PARTNER)), (1, 1))
        self.start(0)
        for p, energy in [(self.h, 163), (self.g, 175)]:
            self.assertEqual((p.get32(DOWN), p.get32(MODE), p.get16(ENERGY)), (0, 0, energy))

    def test_disconnect_restores_energy_and_clears_run(self):
        self.step(140)
        for _ in range(65):
            self.link.tick(False)
        for p, energy in [(self.h, 163), (self.g, 175)]:
            self.assertEqual(p.get16(ENERGY), energy)
            self.assertEqual(bytes(p.u.mem_read(DOWN, 28)), bytes(28))

    def test_side_emitter_hits_and_single_shot_accounting(self):
        self.h.set32(MODE, 4)
        self.h.set32(CLOCK, 95)
        self.h.set16(SAMUS + 0x16, 1184)
        self.h.set16(NATIVE, 0x43)
        self.h.set16(NATIVE + 8, 1260)
        self.h.set16(NATIVE + 10, 736)
        for _ in range(15):
            draw(self.h)
        self.assertEqual(self.h.get16(ENERGY), 24)
        self.assertEqual(self.h.get32(HP), 7)
