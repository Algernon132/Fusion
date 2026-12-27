"""Run v8 ARM code on two synthetic link endpoints."""
import unittest

from test_combat import HP, SELECT, V7, draw, report
from test_coop_v5 import Cable, Endpoint, IO, SAMUS, STATE, runtime

V8 = runtime(8)
ENERGY = 0x03001310
MODE = STATE + 0x88
CLOCK = STATE + 0x8C
CENTER = STATE + 0x90
FRESH = STATE + 0x94


def phase(epoch, tick):
    data = epoch << 8 | tick
    check = 0
    for shift in range(0, 10, 2):
        check ^= data >> shift & 3
    return 0x4000 | check << 10 | data


class SentinelTests(unittest.TestCase):
    def setUp(self):
        self.link = Cable(V8)
        self.host, self.guest = self.link.host, self.link.guest
        for _ in range(16):
            self.link.tick()
        for peer in (self.host, self.guest):
            peer.set16(ENERGY, 199)
            peer.set16(SAMUS + 0x18, 1343)
        self.start(True)

    def start(self, drone):
        self.host.set16(SELECT - 4, 512 if drone else 0)
        self.host.set16(SELECT, 4)
        draw(self.host)
        self.host.set16(SELECT, 0)
        for _ in range(12):
            self.link.tick()
            draw(self.host)
            draw(self.guest)
        for peer in (self.host, self.guest):
            self.assertEqual(peer.get32(MODE), int(drone))
            self.assertEqual(peer.get32(HP), 8)

    def send(self, word):
        self.guest.set16(IO + 0x120, word)
        self.guest.poll(True, True)

    def test_practice_resets_motion_and_last_clock_cannot_restart_it(self):
        self.start(False)
        self.send(phase(1, 98))
        for peer in (self.host, self.guest):
            self.assertEqual(peer.get32(CENTER), 896)
            self.assertEqual(peer.get32(CLOCK), 0)
            self.assertEqual(peer.get32(MODE), 0)

    def test_bad_phase_epoch_replay_and_mode(self):
        self.guest.set32(CLOCK, 42)
        self.guest.set32(FRESH, 10)
        for bit in range(12):
            self.send(phase(1, 43) ^ (1 << bit))
        self.send(phase(2, 43))
        self.send(phase(1, 98))
        self.send(report(1, 0))
        self.assertEqual(self.guest.get32(HP), 8)
        self.assertEqual(self.guest.get32(CLOCK), 42)
        self.send(phase(1, 43))
        self.assertEqual(self.guest.get32(CLOCK), 44)

    def test_one_hit_per_volley_and_nonlethal_floor(self):
        for energy, expected in [(199, 187), (12, 1), (4, 1), (1, 1), (0, 0)]:
            self.host.set16(ENERGY, energy)
            self.host.set32(CLOCK, 62)
            for _ in range(46):
                draw(self.host)
            self.assertEqual(self.host.get16(ENERGY), expected)

    def test_jump_ball_stale_pose_and_stale_clock(self):
        for pose, y, timeout in [(1, 1200, 60), (13, 1343, 60), (14, 1343, 60), (1, 1343, 8)]:
            self.host.set32(STATE + 12, timeout)
            self.host.set16(SAMUS + 0x18, y)
            self.host.u.mem_write(SAMUS + 1, bytes([pose]))
            self.host.set32(CLOCK, 96)
            draw(self.host)
            self.assertEqual(self.host.get16(ENERGY), 199)
        self.guest.set32(FRESH, 0)
        self.guest.set32(CLOCK, 103)
        draw(self.guest)
        self.assertEqual(self.guest.get16(ENERGY), 199)
        self.send(phase(1, 102))
        draw(self.guest)
        self.assertEqual(self.guest.get16(ENERGY), 187)

    def test_disconnect_clears_encounter(self):
        for _ in range(65):
            self.link.tick(False)
        for peer in (self.host, self.guest):
            self.assertEqual(bytes(peer.u.mem_read(MODE, 24)), bytes(24))

    def test_v7_incompatible(self):
        link = Cable(V8)
        link.guest = Endpoint(1, V7)
        for _ in range(10):
            link.tick()
        self.assertEqual((link.host.session_state, link.guest.session_state), (5, 5))
