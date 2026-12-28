"""Run v16 door barriers in assembled ARM code with synthetic native rooms."""
import unittest

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_R0
from test_campaign_route import fixture
from test_coop_v5 import Endpoint, IO, STATE, STOP, runtime
from test_route import INPUT, ROOM, step

V16 = runtime(16, rom=fixture())
PEER = STATE + 0x6C8
LOCAL = STATE + 0x6D0
WAIT = STATE + 0x6D4
RESET = STATE + 0x6DC
SELECTED = (5 << 6) | 4  # fifth visit, upper corridor
LOADED = SELECTED | 32


class VisitTests(unittest.TestCase):
    def setUp(self):
        self.p = Endpoint(1, V16)
        self.p.set32(WAIT, 360)
        self.p.set32(LOCAL, SELECTED)
        self.p.set16(ROOM, 7 << 8)

    def tick(self):
        self.p.set16(INPUT, 16)
        self.p.set16(INPUT + 4, 16)
        step(self.p)
        self.assertEqual(self.p.get16(INPUT), 0)
        self.assertEqual(self.p.get16(INPUT + 4), 0)
        return self.p.u.reg_read(UC_ARM_REG_R0)

    def test_native_reset_and_room_required(self):
        self.p.set32(PEER, LOADED)
        self.assertEqual(self.tick(), 0)
        self.assertEqual(self.p.get32(LOCAL), SELECTED)
        self.p.set32(RESET, 1)
        self.p.set16(ROOM, 6 << 8)
        self.assertEqual(self.tick(), 0)
        self.assertEqual(self.p.get32(LOCAL), SELECTED)
        self.assertEqual(self.p.get32(WAIT), 358)
        self.p.set16(ROOM, 7 << 8)
        self.assertEqual(self.tick(), 0)
        self.assertEqual(self.p.get32(WAIT), 0)

    def test_selection_stale_visit_and_wrong_destination_cannot_release(self):
        self.p.set32(RESET, 1)
        for token in (SELECTED, LOADED - 256, LOADED + 1, LOADED - 256):
            self.p.set32(PEER, token)
            self.assertEqual(self.tick(), 0)
            self.assertEqual(self.p.get32(LOCAL), LOADED)
            self.assertGreater(self.p.get32(WAIT), 0)
        self.p.set32(PEER, LOADED)
        self.assertEqual(self.tick(), 0)
        self.assertEqual(self.p.get32(WAIT), 0)

    def test_missing_reply_requests_exit_even_without_room_or_fresh_link(self):
        self.p.set16(ROOM, 255 << 8)
        for _ in range(359):
            self.assertEqual(self.tick(), 0)
        step(self.p)
        self.assertEqual(self.p.u.reg_read(UC_ARM_REG_R0), 1)

    def test_host_rejects_old_echo_while_waiting_to_depart(self):
        self.p.set32(STATE + 0xD4, 4)
        self.p.set32(STATE + 0xD8, 1)
        self.p.set32(PEER, LOADED - 256)
        self.p.set16(ROOM, 6 << 8)
        self.assertEqual(self.tick(), 0)
        self.assertEqual(self.p.get32(STATE + 0xD4), 4)
        self.assertEqual(self.p.get32(WAIT), 359)

    def test_irq_pairs_bytes_and_freezes_sender_snapshot(self):
        p = self.p
        p.set32(0x03007FFC, 0x03000100)
        p.poll(False, False)
        vector = p.get32(0x03007FFC)
        p.set32(IO + 0x124, 0xFFFFFFFF)

        def irq(host, guest):
            p.set32(IO + 0x120, host | guest << 16)
            p.clear_if = False  # A new completion supersedes the modeled IF clear.
            p.set32(IO + 0x200, 0x00800080)
            p.u.reg_write(UC_ARM_REG_LR, STOP)
            p.set16(IO + 0x128, 0x601F)
            p.u.emu_start(vector, STOP, count=500)

        p.set32(LOCAL, SELECTED)
        irq(0x5100, 0x5100)
        self.assertEqual(p.get16(IO + 0x12A), 0x5201)
        p.set32(LOCAL, LOADED)
        irq(0x5202, 0x5201)
        self.assertEqual(p.get16(IO + 0x12A), 0x5344)
        irq(0x5364, 0x5344)
        self.assertEqual(p.get32(PEER), 0x264)
        irq(0x5301, 0x5344)  # duplicate low byte
        self.assertEqual(p.get32(PEER), 0x264)
        irq(0x5203, 0x5100)  # phase mismatch
        irq(0x5301, 0x5344)
        self.assertEqual(p.get32(PEER), 0x264)
