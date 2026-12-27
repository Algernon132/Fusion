"""Run the v10 negotiation, room reports and exit decisions as ARM code."""
import hashlib
import unittest

from build import BASE_SIZE, make_ips, patch_records
from coop_build import V5_EXT_ADDR
from test_coop_v5 import Cable, Endpoint, IO, SAMUS, STATE, runtime

V10 = runtime(10)
ROOM = 0x0300002C
INPUT = 0x030011E8


def report(actual, target=0):
    data = actual | target << 3
    return 0x7000 | (data ^ 63) << 6 | data


def step(peer):
    peer.poll(True, False, V5_EXT_ADDR + 12)


class RouteTests(unittest.TestCase):
    def setUp(self):
        self.link = Cable(V10)
        self.h, self.g = self.link.host, self.link.guest
        for peer in [self.h, self.g]:
            peer.set16(ROOM, 6 << 8)
            peer.set16(SAMUS + 0x18, 2495)
        for _ in range(40):
            self.link.tick()

    def test_patch_layout_and_previous_release(self):
        self.assertEqual(hashlib.sha256(make_ips(patch_records(9))).hexdigest(),
                         "89d672130fe70074d0a1f7bd03b357c394a5e4b13de4bc12e228fa637b32d961")
        end = 0
        for start, data in sorted(patch_records(10)):
            self.assertGreaterEqual(start, end)
            end = start + len(data)
        self.assertLessEqual(end, BASE_SIZE)

    def test_mixed_build(self):
        link = Cable(V10)
        link.guest = Endpoint(1, runtime(9))
        for _ in range(60):
            link.tick()
        self.assertEqual((link.host.session_state, link.guest.session_state), (5, 5))

    def test_shaft_and_freshness(self):
        for peer in [self.h, self.g]:
            self.assertEqual(peer.remote[1] & 4095, 2480)
            step(peer)
            self.assertEqual(peer.get32(STATE + 0xD0), 1)
            for _ in range(36):
                step(peer)
            self.assertEqual(peer.get32(STATE + 0xD0), 0)

    def test_host_only_and_matching_room(self):
        self.g.set16(INPUT, 68)
        step(self.g)
        self.assertEqual(self.g.get32(STATE + 0xD4), 0)
        self.h.set16(INPUT, 68)
        self.h.set16(ROOM, 3 << 8)
        step(self.h)
        self.assertEqual(self.h.get32(STATE + 0xD0), 0)
        self.h.set16(ROOM, 6 << 8)
        step(self.h)
        self.assertEqual(self.h.get32(STATE + 0xD4), 4)

    def test_bad_reports_do_not_refresh_or_redirect(self):
        for peer in [self.h, self.g]:
            slot = IO + (0x120 if peer.role else 0x122)
            peer.set32(STATE + 0xC8, 1)
            for word in (report(0), report(5), report(3, 1), report(4) ^ 1,
                         report(3, 3), report(3, 5)):
                peer.set16(slot, word)
                peer.poll(True, True)
                self.assertEqual(peer.get32(STATE + 0xC4), 3)
                self.assertEqual(peer.get32(STATE + 0xC8), 1)
            peer.set16(slot, report(3, 4))
            peer.poll(True, True)
            self.assertEqual(peer.get32(STATE + 0xC4), 35 if peer.role else 3)

    def test_walk_to_landing(self):
        self.h.set16(INPUT, 32)
        self.h.set16(SAMUS + 0x16, 288)
        step(self.h)
        self.assertEqual(self.h.get32(STATE + 0xD4), 0)
        self.h.set16(SAMUS + 0x18, 575)
        step(self.h)
        self.assertEqual(self.h.get32(STATE + 0xD4), 4)
