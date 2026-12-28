"""Exercise the compiled v5 and v6 SIO transport on two modeled ARM7 endpoints."""

import struct
import unittest

from coop_build import ADDR, HOOKS, V5_EXT_ADDR, assemble
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UC_HOOK_CODE, UC_HOOK_MEM_WRITE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP


IO = 0x04000000
STATE = 0x03006000
SAMUS = 0x03001244
IF = IO + 0x202
SIOCNT = IO + 0x128
SEND = IO + 0x12A
STOP = 0x03007000


def runtime(version, rom=None):
    records = dict(assemble(version, rom=rom))
    base = records[ADDR - 0x08000000]
    ext = records[V5_EXT_ADDR - 0x08000000]
    marker = base.rindex(struct.pack("<I", 0x434F4F34))
    poll, prepare = struct.unpack_from("<II", base, marker + 4 + 4 * len(HOOKS))
    return base, ext, poll, prepare


V5 = runtime(5)
V6 = runtime(6)


class Endpoint:
    def __init__(self, role, code=V5):
        base, extension, self.entry, self.prepare = code
        self.role = role
        self.u = Uc(UC_ARCH_ARM, UC_MODE_ARM)
        for address, size in (
            (0x0879F000, 0xA000),
            (0x02000000, 0x40000),
            (0x03000000, 0x8000),
            (IO, 0x1000),
        ):
            self.u.mem_map(address, size)
        self.u.mem_write(ADDR, base)
        self.u.mem_write(V5_EXT_ADDR, extension)
        self.u.reg_write(UC_ARM_REG_SP, 0x03007E00)
        self.configured = False
        self.clear_if = False
        self.started = False
        self.u.hook_add(UC_HOOK_CODE, self.step)
        self.u.hook_add(UC_HOOK_MEM_WRITE, self.write)
        self.set32(STATE, 0x434F4F50)
        self.set16(SAMUS + 0x16, 0x400 - 0x100 * role)
        self.set16(SAMUS + 0x18, 0x500)
        self.set16(SAMUS + 0x12, 0x10 if not role else 0x20)
        self.u.mem_write(SAMUS + 1, b"\x01")
        self.u.mem_write(SAMUS + 7, b"\x01")

    def set16(self, address, value):
        self.u.mem_write(address, struct.pack("<H", value & 0xFFFF))

    def set32(self, address, value):
        self.u.mem_write(address, struct.pack("<I", value & 0xFFFFFFFF))

    def get16(self, address):
        return struct.unpack("<H", self.u.mem_read(address, 2))[0]

    def get32(self, address):
        return struct.unpack("<I", self.u.mem_read(address, 4))[0]

    def step(self, u, address, size, _):
        if self.clear_if:
            self.set16(IF, 0)
            self.clear_if = False

    def write(self, u, access, address, size, value, _):
        if address == IF and value & 0x80:
            self.clear_if = True
        if address == SIOCNT and value & 0x80:
            self.started = True

    def poll(self, attached, completed, entry=None):
        self.started = False
        if self.configured:
            status = 0x6003 | (8 if attached else 0)
            if self.role:
                status |= 0x14
            self.set16(SIOCNT, status)
        else:
            self.set16(SIOCNT, 0)
        self.set16(IF, 0x80 if completed else 0)
        self.u.reg_write(UC_ARM_REG_LR, STOP)
        self.u.emu_start(entry or self.entry, STOP, count=50000)
        if self.u.reg_read(UC_ARM_REG_PC) != STOP:
            raise AssertionError("v5 link poll did not return")
        self.configured = self.get16(SIOCNT) & 0x7000 == 0x6000

    @property
    def session_state(self):
        return self.get32(STATE + 0x34)

    @property
    def remote(self):
        return (
            self.get16(STATE + 40),
            self.get16(STATE + 42),
            self.get16(STATE + 44),
        )


class Cable:
    def __init__(self, code=V5):
        self.host = Endpoint(0, code)
        self.guest = Endpoint(1, code)
        self.completed = [False, False]
        self.slots = [0xFFFF, 0xFFFF]

    def tick(self, attached=True, *, lose_host_to_guest=False,
             lose_guest_to_host=False, corrupt_guest=False):
        self.guest.set16(IO + 0x120, self.slots[0])
        self.guest.set16(IO + 0x122, self.slots[1])
        self.host.set16(IO + 0x120, self.slots[0])
        self.host.set16(IO + 0x122, self.slots[1])
        self.host.set16(IO + 0x124, 0xFFFF)
        self.host.set16(IO + 0x126, 0xFFFF)
        self.guest.set16(IO + 0x124, 0xFFFF)
        self.guest.set16(IO + 0x126, 0xFFFF)
        self.guest.poll(attached, self.completed[1])
        self.host.poll(attached, self.completed[0])
        self.completed = [False, False]
        if not attached or not self.host.started:
            return
        words = [self.host.get16(SEND), self.guest.get16(SEND)]
        if corrupt_guest:
            words[1] ^= 1
        self.slots = words
        if lose_host_to_guest:
            self.slots[0] = 0xFFFF
        if lose_guest_to_host:
            self.slots[1] = 0xFFFF
        self.completed = [True, True]


class CooperativeV5Tests(unittest.TestCase):
    def test_handshake_compact_pose_and_stale_sequence_rejection(self):
        cable = Cable()
        for _ in range(20):
            cable.tick()
        host, guest = cable.host, cable.guest
        self.assertEqual((host.session_state, guest.session_state), (4, 4))
        self.assertEqual((host.get32(STATE + 8), guest.get32(STATE + 8)), (1, 0x11))

        guest_x, guest_y = 0x490, 0x514
        guest.set16(SAMUS + 0x16, guest_x)
        guest.set16(SAMUS + 0x18, guest_y)
        guest.u.mem_write(SAMUS + 7, b"\x02")
        for _ in range(8):
            cable.tick()
        remote_x, remote_y, _ = host.remote
        self.assertLessEqual(abs((remote_x & 0xFFF) - (guest_x & 0xFFF)), 7)
        self.assertLessEqual(abs((remote_y & 0x7FF) - (guest_y & 0x7FF)), 7)
        self.assertEqual((remote_y >> 11) & 7, 2)

        accepted = host.remote
        for index in range(8):
            cable.tick(corrupt_guest=index % 2 == 0)
        self.assertEqual(host.remote, accepted)

    def active_cable(self):
        cable = Cable()
        for _ in range(20):
            cable.tick()
        self.assertEqual(cable.host.session_state, 4)
        return cable

    def deliver(self, host, *words):
        for word in words:
            host.set16(IO + 0x122, word)
            host.poll(True, True)

    def test_draw_consumes_completion_without_starting_transfer(self):
        host = self.active_cable().host
        host.set16(IO + 0x122, 0x8000)
        host.poll(True, True, host.prepare)
        self.assertFalse(host.started)
        self.assertEqual(host.get32(STATE + 20), 1)
        host.poll(True, False)
        self.assertTrue(host.started)

    def test_pose_is_independent_of_aim_and_uses_safe_frame(self):
        cable = self.active_cable()
        for pose in (0, 1, 2, 3, 32, 47):
            for aim in (0, 2, 5):
                cable.guest.u.mem_write(SAMUS + 1, bytes([pose]))
                cable.guest.u.mem_write(SAMUS + 7, bytes([aim]))
                cable.guest.u.mem_write(SAMUS + 0x22, bytes([64]))
                for _ in range(5):
                    cable.tick()
                _, y, rendering = cable.host.remote
                self.assertEqual(y >> 11, aim)
                self.assertEqual(rendering, pose if pose <= 3 else 0)

    def test_bad_tags_cannot_commit_or_refresh(self):
        host = self.active_cable().host
        before = host.remote
        timer = host.get32(STATE + 12)
        # Each pair would pass parity and bounds without tag validation.
        for pair in ((0, 0x4000), (0, 0xc000), (0x8000, 0x4000)):
            self.deliver(host, *pair)
            self.assertEqual(host.remote, before)
        self.assertEqual(host.get32(STATE + 12), timer - 6)

    def test_incompatible_then_disconnect_and_rejoin(self):
        cable = self.active_cable()
        cable.slots[1] = 0x5a00
        cable.tick()
        self.assertEqual(cable.host.session_state, 5)
        self.assertEqual(cable.host.remote, (0, 0, 0))
        for _ in range(65):
            cable.tick(attached=False)
        self.assertEqual(cable.host.session_state, 1)
        for _ in range(20):
            cable.tick()
        for peer in (cable.host, cable.guest):
            self.assertEqual(peer.session_state, 4)
            self.assertEqual(peer.get32(STATE + 0x40), 1)

    def test_completed_serial_errors_expire_session(self):
        host = self.active_cable().host
        self.deliver(host, *([0xffff] * 60))
        self.assertEqual(host.session_state, 1)
        self.assertEqual(host.remote, (0, 0, 0))
        self.assertEqual(host.get16(SEND), 0x5a01)

    def test_sequence_wrap_loss_duplicate_and_replay(self):
        host = self.active_cable().host

        def pose(seq, x):
            first = (seq << 11) | (x >> 3)
            parity = first.bit_count() & 1
            return 0x8000 | first | (parity << 13), 0xc000 | ((seq & 1) << 13)

        seq = host.get32(STATE + 0x3c)
        for index in range(1, 5):
            seq = (seq + 1) % 4
            self.deliver(host, *pose(seq, 8 * index))
            self.assertEqual(host.remote[0], 8 * index)
        self.deliver(host, *pose(seq, 40))
        self.deliver(host, *pose((seq - 1) % 4, 24))
        self.assertEqual(host.remote[0], 32)
        self.deliver(host, *pose((seq + 2) % 4, 48))
        self.assertEqual(host.remote[0], 48)

    def test_lost_host_hello_and_welcome_recover(self):
        cable = Cable()
        cable.tick()
        cable.tick(lose_host_to_guest=True)
        for _ in range(20):
            cable.tick()
        self.assertEqual((cable.host.session_state, cable.guest.session_state), (4, 4))

        cable = Cable()
        cable.tick()
        cable.tick()
        cable.tick(lose_host_to_guest=True)
        for _ in range(20):
            cable.tick()
        self.assertEqual((cable.host.session_state, cable.guest.session_state), (4, 4))

    def test_disconnect_times_out_hides_peer_and_reconnects(self):
        cable = Cable()
        for _ in range(20):
            cable.tick()
        self.assertEqual((cable.host.session_state, cable.guest.session_state), (4, 4))
        for _ in range(130):
            cable.tick(attached=False)
        self.assertEqual((cable.host.get32(STATE + 12), cable.guest.get32(STATE + 12)), (0, 0))
        self.assertEqual((cable.host.get32(STATE + 48), cable.guest.get32(STATE + 48)), (0, 0))
        for _ in range(20):
            cable.tick()
        self.assertEqual((cable.host.session_state, cable.guest.session_state), (4, 4))


class CooperativeV6Tests(unittest.TestCase):
    def test_latched_words_survive_cleared_interrupts(self):
        for side in (0, 1, None):
            with self.subTest(side=side):
                cable = Cable(V6)
                for _ in range(24):
                    if side is None:
                        cable.completed = [False, False]
                    else:
                        cable.completed[side] = False
                    cable.tick()
                for peer, x in ((cable.host, 0x300), (cable.guest, 0x400)):
                    self.assertEqual(peer.session_state, 4)
                    self.assertEqual(peer.remote[0] & 4095, x)
                    # Connected status with frozen registers is not activity.
                    for _ in range(61):
                        peer.poll(True, False)
                    self.assertEqual(peer.session_state, 1)
                    self.assertEqual(peer.remote, (0, 0, 0))

    def test_mixed_versions_never_render_each_other(self):
        cable = Cable(V6)
        cable.guest = Endpoint(1, V5)
        for _ in range(20):
            cable.tick()
        for peer in (cable.host, cable.guest):
            self.assertEqual(peer.session_state, 5)
            self.assertEqual(peer.get32(STATE + 0x40), 0)

    def test_native_motion_and_safe_fallback(self):
        cable = Cable(V6)
        guest = cable.guest
        samples = [(0, 0, 0, 0), (4, 4, 4, 2), (7, 1, 7, 1),
                   (13, 0, 13, 0), (32, 127, 0, 0), (3, 255, 3, 0)]
        samples += [(pose, f, pose, f) for pose, count in ((3, 10), (11, 8))
                    for f in range(count)]
        samples += [(14, f, 14, f & 6) for f in range(8)]
        for pose, frame, expected_pose, expected_frame in samples:
            guest.u.mem_write(SAMUS + 1, bytes([pose]))
            guest.u.mem_write(SAMUS + 0x22, bytes([frame]))
            for _ in range(8):
                cable.tick()
            self.assertEqual(cable.host.remote[2], expected_pose | (expected_frame << 6))

    def test_standing_aim_and_facing_are_independent(self):
        cable = Cable(V6)
        cable.guest.u.mem_write(SAMUS + 1, bytes([0]))
        for aim in range(6):
            cable.guest.u.mem_write(SAMUS + 7, bytes([aim]))
            cable.guest.set16(SAMUS + 0x12, 0x20 if aim & 1 else 0x10)
            for _ in range(8):
                cable.tick()
            x, y, pose = cable.host.remote
            self.assertEqual((x >> 12, y >> 11, pose), (aim & 1, aim, 0))


if __name__ == "__main__":
    unittest.main()
