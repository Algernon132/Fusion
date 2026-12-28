"""Run the v12 Navigation Room state changes against two ARM endpoints."""
import hashlib
import unittest

from build import make_ips, patch_records
from test_coop_v5 import Cable, Endpoint, IO, SAMUS, STATE, runtime
from test_route import ROOM, INPUT, report, step
from test_vanilla import V11

V12 = runtime(12)
STAGE = STATE + 0xE4
DEST = STATE + 0xD4
PEER = STATE + 0xC4


class NavigationTests(unittest.TestCase):
    def setUp(self):
        self.link = Cable(V12)
        self.h, self.g = self.link.host, self.link.guest
        for peer in (self.h, self.g):
            peer.set16(ROOM, 16 << 8)
        self.exchange()

    def exchange(self):
        for _ in range(36):
            self.link.tick()

    def test_v11_frozen_and_incompatible(self):
        self.assertEqual(hashlib.sha256(make_ips(patch_records(11))).hexdigest(),
                         "8d1a982841c7acecb75eb9617710d5aa6d43e96d3ea89d1623ed45618fa262df")
        link = Cable(V12)
        link.guest = Endpoint(1, V11)
        for _ in range(40):
            link.tick()
        self.assertEqual((link.host.session_state, link.guest.session_state), (5, 5))

    def test_separate_readers(self):
        for peer in (self.h, self.g):
            step(peer)
            self.assertEqual(peer.get16(SAMUS + 0x16), 608)
            self.assertEqual(peer.get16(SAMUS + 0x18), 639)
            peer.set16(SAMUS + 1, 54)
            step(peer)
            self.assertEqual(peer.get32(STAGE), 1)
        self.h.set16(SAMUS + 1, 58)
        step(self.h)
        self.h.set16(SAMUS + 0x16, 224)
        self.h.set16(INPUT, 32)
        self.exchange()
        step(self.h)
        self.assertEqual(self.h.get32(PEER), 6)
        self.assertEqual(self.h.get32(DEST), 0)
        self.g.set16(SAMUS + 1, 58)
        step(self.g)
        self.exchange()
        step(self.h)
        self.assertEqual(self.h.get32(PEER), 54)
        self.assertEqual(self.h.get32(DEST), 7)

    def test_station_ack_only(self):
        for word in (report(6, 6) ^ 1, report(5, 5), report(7, 7),
                     report(6, 7), report(6, 5)):
            self.h.set16(IO + 0x122, word)
            self.h.poll(True, True)
            self.assertEqual(self.h.get32(PEER), 6)

    def test_no_shortcut_from_unrelated_pose(self):
        self.h.set16(SAMUS + 1, 58)
        step(self.h)
        self.assertEqual(self.h.get32(STAGE), 0)

    def test_lower_exits_only(self):
        for room, target in [(18, 4), (20, 6)]:
            for peer in (self.h, self.g):
                peer.set16(ROOM, room << 8)
            self.exchange()
            self.h.set16(INPUT, 16)
            self.h.set16(SAMUS + 0x16, 840)
            self.h.set16(SAMUS + 0x18, 575)
            step(self.h)
            self.assertEqual(self.h.get32(DEST), 0)
            self.h.set16(SAMUS + 0x18, 2495 if room == 18 else 1855)
            step(self.h)
            self.assertEqual(self.h.get32(DEST), target)
            self.h.set32(DEST, 0)
