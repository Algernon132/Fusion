"""Exercise v13 route and native encounter logic on paired ARM endpoints."""
import hashlib
import unittest

from build import make_ips, patch_records
from test_coop_v5 import Cable, Endpoint, IO, SAMUS, STATE, runtime
from test_campaign_route import fixture
from test_navigation import V12, DEST
from test_route import INPUT, ROOM, step

V13 = runtime(13)
V15 = runtime(15, rom=fixture())
ACTOR = 0x030001B0
HP = ACTOR + 20
EVENT = 0x03000B87


class EncounterTests(unittest.TestCase):
    def pair(self, room, actor=0, hp=0):
        self.link = Cable(V13)
        self.h, self.g = self.link.host, self.link.guest
        for peer in (self.h, self.g):
            peer.set16(ROOM, room << 8)
            peer.set16(ACTOR, 1)
            peer.set16(ACTOR + 29, actor)
            peer.set16(HP, hp)
        self.exchange()

    def exchange(self):
        for _ in range(40):
            self.link.tick()
            step(self.h)
            step(self.g)

    def test_v13_patch_baseline(self):
        self.assertEqual(hashlib.sha256(make_ips(patch_records(13))).hexdigest(),
                         "f6bd5abc873891030e51477589109fc994870191b6ecdaa235edef1fbe35ae2c")

    def test_v12_frozen_and_incompatible(self):
        self.assertEqual(hashlib.sha256(make_ips(patch_records(12))).hexdigest(),
                         "cfc81b3821266c065047add79986f57098295f9d9960bc3df9bd955c189bb2be")
        link = Cable(V13)
        link.guest = Endpoint(1, V12)
        for _ in range(40):
            link.tick()
        self.assertEqual((link.host.session_state, link.guest.session_state), (5, 5))

    def test_door_contact(self):
        for room, y, direction, old, near, target in [
                (0, 703, 32, 272, 196, 2), (3, 703, 16, 1776, 1856, 1),
                (6, 575, 32, 340, 196, 4), (6, 2495, 16, 816, 896, 2),
                (20, 575, 32, 272, 196, 8), (23, 1279, 32, 1216, 1152, 9)]:
            with self.subTest(room=room, direction=direction):
                self.pair(room)
                self.h.set16(SAMUS + 0x18, y)
                self.h.set16(INPUT, direction)
                self.h.set16(SAMUS + 0x16, old)
                step(self.h)
                self.assertEqual(self.h.get32(DEST), 0)
                self.h.set16(SAMUS + 0x16, near)
                step(self.h)
                self.assertEqual(self.h.get32(DEST), target)

    def test_preview_is_opt_in(self):
        self.pair(71)
        self.h.set16(INPUT, 68)
        step(self.h)
        self.assertEqual(self.h.get32(DEST), 0)
        self.h.set16(INPUT, 68 | 512)
        step(self.h)
        self.assertEqual(self.h.get32(DEST), 10)

    def test_simultaneous_hits_and_repeated_reports(self):
        self.pair(38, 58, 150)
        self.g.set16(HP, 140)
        self.h.set16(HP, 140)
        self.exchange()
        self.exchange()
        self.assertEqual((self.h.get16(HP), self.g.get16(HP)), (130, 130))

    def test_native_death_and_replacement(self):
        self.pair(71, 118, 4)
        self.g.set16(HP, 0)
        self.exchange()
        self.assertEqual(self.h.get16(HP), 0)
        self.assertEqual(self.h.get16(ACTOR + 36) & 255, 87)
        self.h.set16(ACTOR + 29, 56)
        self.h.set16(HP, 1)
        self.exchange()
        self.assertEqual(self.h.get16(HP), 1)

    def test_wrong_room_and_transformation(self):
        self.pair(38, 58, 1)
        self.assertEqual(self.h.get32(STATE + 0x680), 0)
        for peer in (self.g, self.h):
            peer.set16(HP, 150)
        self.exchange()
        for word in (0x4003, 0x4402 ^ 0x800, 0x44FF):
            self.h.set16(IO + 0x122, word)
            self.h.poll(True, True)
            step(self.h)
            self.assertEqual(self.h.get16(HP), 150)


class ReturnTripTests(unittest.TestCase):
    def test_v14_rejects_practice_only_version(self):
        link = Cable(runtime(14))
        link.guest = Endpoint(1, V13)
        for _ in range(40):
            link.tick()
        self.assertEqual((link.host.session_state, link.guest.session_state), (5, 5))

    def test_upper_exit_requires_new_briefing(self):
        link = Cable(runtime(14))
        for peer in (link.host, link.guest):
            peer.set16(ROOM, 18 << 8)
        for _ in range(40):
            link.tick()
        host = link.host
        host.set16(INPUT, 68)
        for event in (1, 2, 3):
            host.set16(0x03000B86, event << 8)
            step(host)
            self.assertEqual(host.get32(DEST), 11 if event == 3 else 0)


def report_v15(source, target=0):
    payload = source | target << 5
    check = 0
    for shift in range(0, 10, 2):
        check ^= payload >> shift & 3
    return 0x7000 | check << 10 | payload


class DataRoomTests(unittest.TestCase):
    def setUp(self):
        self.link = Cable(V15)
        self.h, self.g = self.link.host, self.link.guest

    def exchange(self):
        for _ in range(40):
            self.link.tick()
            step(self.h)
            step(self.g)

    def pair(self, room, event):
        for peer in (self.h, self.g):
            peer.set16(ROOM, room << 8)
            peer.u.mem_write(EVENT, bytes([event]))
            peer.set32(DEST, 0)
            peer.set32(STATE + 0xD8, 0)
        self.exchange()

    def test_v14_is_frozen_and_v15_refuses_it(self):
        self.assertEqual(hashlib.sha256(make_ips(patch_records(14))).hexdigest(),
                         "a908f3dcfc3717dc0282e82f84d7e4d10705ecbc6e952e81988a04d6d87c224e")
        self.link.guest = Endpoint(1, runtime(14))
        for _ in range(40):
            self.link.tick()
        self.assertEqual((self.h.session_state, self.link.guest.session_state), (5, 5))

    def test_native_data_route_rooms_are_distinct(self):
        self.exchange()
        expected = {
            70: 14, 33: 15, 21: 16, 9: 17, 12: 18, 61: 19,
            60: 20, 13: 21, 35: 22, 10: 23, 14: 25, 41: 26,
            19: 27, 34: 28, 40: 29, 42: 30, 32: 31,
        }
        for room, route in expected.items():
            self.h.set16(ROOM, room << 8)
            step(self.h)
            payload = report_v15(route)
            self.h.set16(IO + 0x122, payload)
            self.h.poll(True, True)
            self.assertEqual(self.h.get32(STATE + 0xC4) & 31, route)

    def test_campaign_branch_and_elevator_shortcuts(self):
        for room, event, keys, destination in [
                (18, 3, 4 | 16, 14),
                (70, 4, 4 | 16, 15),
                (61, 4, 4 | 64, 20),
                (60, 4, 4 | 32, 21),
                (40, 7, 4 | 16, 30),
                (42, 7, 4 | 16, 8)]:
            with self.subTest(room=room):
                self.link = Cable(V15)
                self.h, self.g = self.link.host, self.link.guest
                self.pair(room, event)
                self.h.set16(INPUT, keys)
                step(self.h)
                self.assertEqual(self.h.get32(DEST), destination)

    def test_data_room_waits_for_both_native_downloads(self):
        for peer in (self.h, self.g):
            peer.set16(ROOM, 40 << 8)
        self.h.u.mem_write(EVENT, b"\x07")
        self.g.u.mem_write(EVENT, b"\x06")
        self.exchange()
        self.h.set16(INPUT, 4 | 16)
        step(self.h)
        self.assertEqual(self.h.get32(DEST), 0)

        self.g.u.mem_write(EVENT, b"\x07")
        self.h.set16(INPUT, 0)
        self.exchange()
        self.h.set16(INPUT, 4 | 16)
        step(self.h)
        self.assertEqual(self.h.get32(DEST), 30)

    def test_legitimate_arachnus_shares_damage(self):
        self.h.set32(STATE + 0xE8, 1)
        self.g.set32(STATE + 0xE8, 1)
        for peer in (self.h, self.g):
            peer.set16(ROOM, 38 << 8)
            peer.u.mem_write(EVENT, b"\x07")
            peer.set16(ACTOR, 1)
            peer.u.mem_write(ACTOR + 29, b"\x3a")
            peer.set16(HP, 150)
        self.exchange()
        self.h.set16(HP, 140)
        self.g.set16(HP, 140)
        self.exchange()
        self.exchange()
        self.assertEqual((self.h.get16(HP), self.g.get16(HP)), (130, 130))

    def test_campaign_mark_preserves_arachnus_after_defeat(self):
        for peer in (self.h, self.g):
            peer.set16(ROOM, 38 << 8)
            peer.u.mem_write(EVENT, b"\x0a")
        self.exchange()
        self.assertEqual(self.h.get32(STATE + 0xC4) & 31, 10)
        for peer in (self.h, self.g):
            peer.set32(STATE + 0xE8, 1)
        self.exchange()
        self.assertEqual(self.h.get32(STATE + 0xC4) & 31, 24)
