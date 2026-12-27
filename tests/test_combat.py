"""v7 transport faults and native slot tests. Only synthetic RAM is used."""
import unittest

from unicorn.arm_const import UC_ARM_REG_R4
from coop_build import V5_EXT_ADDR
from test_coop_v5 import Cable, Endpoint, IO, STATE, V6, runtime

V7 = runtime(7)
NATIVE = 0x03000960
REMOTE = STATE + 0x580
HP = STATE + 0x70
DAMAGE = STATE + 0x78
SELECT = 0x030011EC


def draw(peer):
    peer.u.reg_write(UC_ARM_REG_R4, STATE)
    peer.set16(0x030011EE, 0)
    peer.poll(True, False, V5_EXT_ADDR + 4)


def report(epoch, value):
    payload = (epoch << 4) | value
    return 0x7000 | ((payload ^ 63) << 6) | payload


class CombatTests(unittest.TestCase):
    def setUp(self):
        self.cable = Cable(V7)
        self.host = self.cable.host
        self.guest = self.cable.guest
        for _ in range(16):
            self.cable.tick()

    def send(self, peer, *words):
        for word in words:
            peer.set16(IO + (0x120 if peer.role else 0x122), word)
            peer.poll(True, True)

    def start_round(self):
        self.host.set16(SELECT, 4)
        draw(self.host)
        self.host.set16(SELECT, 0)
        for _ in range(10):
            self.cable.tick()
        self.assertEqual((self.host.get32(HP), self.guest.get32(HP)), (8, 8))

    def test_repeated_cumulative_damage_and_previous_round(self):
        self.start_round()
        self.send(self.host, report(1, 2), report(1, 2), report(1, 1))
        self.assertEqual(self.host.get32(HP), 6)
        self.send(self.host, report(1, 5))
        self.assertEqual(self.host.get32(HP), 3)
        self.send(self.host, report(1, 8) ^ 4, report(1, 9))
        self.assertEqual(self.host.get32(HP), 3)
        self.start_round()
        self.send(self.host, report(1, 8))
        self.assertEqual(self.host.get32(HP), 8)

    def test_lost_damage_report_is_repaired(self):
        self.start_round()
        self.guest.set32(DAMAGE, 3)
        self.guest.set32(STATE + 0x6c, 0)
        lost = False
        for _ in range(55):
            self.cable.tick()
            if not lost and self.cable.slots[1] == report(1, 3):
                self.cable.slots[1] = 0xffff
                lost = True
        self.assertTrue(lost)
        self.assertEqual((self.host.get32(HP), self.guest.get32(HP)), (5, 5))

    def test_first_and_last_native_slots_and_despawn(self):
        for n, kind in ((0, 1), (15, 10)):
            slot = NATIVE + n * 32
            self.guest.set16(slot, 0x43)
            self.guest.set16(slot + 8, 1260)
            self.guest.set16(slot + 10, 852)
            self.guest.u.mem_write(slot + 15, bytes([kind, 1]))
        original = self.guest.u.mem_read(NATIVE, 512)
        draw(self.guest)
        self.assertEqual(self.guest.u.mem_read(NATIVE, 512), original)
        for _ in range(12):
            self.cable.tick()
        for n, kind in ((0, 1), (15, 3)):
            remote = REMOTE + n * 16
            self.assertEqual(self.host.get32(remote), 852)
            self.assertEqual(self.host.get16(remote + 12) >> 8, kind)
            self.guest.set16(NATIVE + n * 32, 0)
        draw(self.guest)
        for _ in range(12):
            self.cable.tick()
        for n in (0, 15):
            self.assertEqual(self.host.get32(REMOTE + n * 16 + 12), 0)

    def test_partial_corrupt_and_stale_visuals(self):
        # Slot 0, x=128, y=0. One set data bit requires a parity bit.
        self.send(self.host, 0x6000, 0x0010, 0x6000)
        self.assertEqual(self.host.get32(REMOTE + 12), 0)
        self.send(self.host, 0x2010, 0x6000)
        self.assertEqual(self.host.get32(REMOTE), 132)
        for _ in range(23):
            draw(self.host)
        self.assertEqual(self.host.get16(REMOTE + 12) & 255, 0)
        self.send(self.host, 0x2010, 0x6000)
        for _ in range(62):
            self.host.poll(False, False)
        self.assertEqual(self.host.get32(REMOTE + 12), 0)

    def test_only_primary_projectile_hits_once(self):
        self.start_round()
        self.host.set16(NATIVE, 0x43)
        self.host.set16(NATIVE + 8, 1260)
        self.host.set16(NATIVE + 10, 896)
        self.host.u.mem_write(NATIVE + 15, bytes([6, 1, 0, 0, 1]))
        draw(self.host)
        self.assertEqual(self.host.get32(HP), 8)
        self.host.u.mem_write(NATIVE + 19, bytes([0]))
        for _ in range(6):
            draw(self.host)
        self.assertEqual(self.host.get32(HP), 5)

    def test_v6_peer_rejected(self):
        cable = Cable(V7)
        cable.guest = Endpoint(1, V6)
        for _ in range(10):
            cable.tick()
        self.assertEqual((cable.host.session_state, cable.guest.session_state), (5, 5))


if __name__ == "__main__":
    unittest.main()
