"""Synthetic fault regressions, separate from the two-core v11 route."""
import unittest

from stress_v11 import Peer, RouteMonitor
from test_combat import NATIVE, REMOTE, draw
from test_coop_v5 import Cable, STATE, SAMUS
from test_route import ROOM, INPUT, step
from test_vanilla import V11


class ArmRecoveryTests(unittest.TestCase):
    def setUp(self):
        self.link = Cable(V11)
        self.peers = self.link.host, self.link.guest
        for peer in self.peers:
            peer.set16(ROOM, 6 << 8)
            peer.set16(SAMUS + 0x16, 360 + peer.role*320)
            peer.set16(SAMUS + 0x18, 2495)
        self.exchange()

    def exchange(self):
        for _ in range(48):
            self.link.tick()
        for i, peer in enumerate(self.peers):
            step(peer)
            self.assertEqual(peer.session_state, 4)
            self.assertEqual(peer.get32(STATE + 8), 1+16*i)
            self.assertTrue(peer.get32(STATE + 0xd0))
            other = self.peers[1-i]
            self.assertEqual(peer.remote[0] & 4095, other.get16(SAMUS+0x16) & ~7)
            self.assertEqual(peer.remote[1] & 4095, other.get16(SAMUS+0x18) & ~15)

    def test_timeout_clears_pending_door_and_received_beam(self):
        host, guest = self.peers
        host.set16(NATIVE, 0x13)
        host.set16(NATIVE+10, 512)
        host.set16(NATIVE+8, 392)
        draw(host)
        for _ in range(20):
            self.link.tick()
            if guest.get16(REMOTE+12):
                break
        self.assertTrue(guest.get16(REMOTE+12))
        host.set16(INPUT, 68)
        step(host)
        self.assertEqual(host.get32(STATE+0xd4), 4)
        host.set16(INPUT, 0)
        host.set16(NATIVE, 0)
        for _ in range(80):
            self.link.tick(attached=False)
        for peer in self.peers:
            self.assertEqual(peer.session_state, 1)
            self.assertEqual(peer.remote, (0, 0, 0))
            for offset in (12, 0x40, 0x58, 0x64, 0xc4, 0xc8, 0xd0, 0xd4, 0xd8):
                self.assertEqual(peer.get32(STATE+offset), 0)
            self.assertEqual(peer.u.mem_read(STATE+0x480, 512), bytes(512))
        self.exchange()
        self.assertEqual(host.get32(STATE+0xd4), 0)
        self.assertEqual(guest.get16(REMOTE+12), 0)

    def test_repeated_one_way_losses_converge_on_new_coordinates(self):
        for cycle in range(4):
            for _ in range(100):
                self.link.tick(lose_host_to_guest=cycle % 2 == 0,
                               lose_guest_to_host=cycle % 2 == 1)
            stale = self.peers[1-cycle % 2]
            self.assertFalse(stale.get32(STATE+0x40))
            for i, peer in enumerate(self.peers):
                peer.set16(SAMUS+0x16, 340+cycle*40+i*160)
            self.exchange()


def pair():
    blank = Peer(*([0]*len(Peer._fields)))
    return tuple(blank._replace(phase=2, state=4, role=1+16*i, timer=59, valid=1, same=1,
                                x=500+400*i, rx=(900-400*i) & ~7, gear=1) for i in (0, 1))


class DiagnosticTests(unittest.TestCase):
    def setUp(self):
        self.m = RouteMonitor()
        self.m.cut("idle", [470, 0, 400, 0, 0, 0])

    def sample(self, age, **changes):
        a, b = pair()
        if age < 150:
            a, b = (p._replace(state=1, timer=0, valid=0, same=0, rx=0) for p in (a, b))
        self.m.observe(self.m.frame+1, 0, age, 1 if age < 150 else 2, (a._replace(**changes), b))

    def test_clean_recovery_then_flap(self):
        for age in range(180):
            self.sample(age)
        self.assertFalse(self.m.failed)
        self.sample(180, state=1)
        self.assertIn("session_flap", self.m.failed)

    def test_ghosts_and_stale_positions(self):
        for age in range(180):
            if age == 112:
                self.sample(age, effects=1)
            elif age >= 150:
                self.sample(age, effects=2, rx=800)
            else:
                self.sample(age)
        for reason in ("stale_on_timeout", "replayed_shot", "rejoin_position", "stale_pose"):
            self.assertIn(reason, self.m.failed)

    def test_duplicate_attachment_or_unexpected_draw(self):
        self.sample(0, draw=1, role=17, gear=0)
        self.m.observe(471, 0, 1, 3, pair())
        for reason in ("peripheral_count", "role_changed", "unsafe_draw", "equipment_changed"):
            self.assertIn(reason, self.m.failed)

    def test_truncated_run_fails_closed(self):
        self.m.consume("SAVES_OK")
        self.assertFalse(self.m.report(1, 0)["passed"])
