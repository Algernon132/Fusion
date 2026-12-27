"""Run the v4 packet code on two modeled ARM7 SIO endpoints.

Tests deliberately model the link registers rather than claiming to run
a hardware link. Native physics and rendering are smoke-tested separately.
"""
import hashlib
import json
import struct
import unittest
from build import make_ips, patch_records
from coop_build import ADDR, HOOKS, assemble
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UC_HOOK_MEM_WRITE, UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_LR, UC_ARM_REG_SP

IO = 0x04000000
STATE = 0x03006000
SAMUS = 0x03001244
IF = IO + 0x202
SIOCNT = IO + 0x128
SEND = IO + 0x12a
STOP = 0x03007000
CODE = assemble()[-1][1]
MARKER = CODE.rindex(struct.pack("<I", 0x434f4f34))
POLL = struct.unpack_from("<I", CODE, MARKER + 4 + 4*len(HOOKS))[0]

class Endpoint:
    def __init__(self, role):
        self.role = role
        self.u = Uc(UC_ARCH_ARM, UC_MODE_ARM)
        for a, n in [(ADDR, 0x4000), (0x03000000, 0x8000), (IO, 0x1000)]:
            self.u.mem_map(a, n)
        self.u.mem_write(ADDR, CODE)
        self.u.reg_write(UC_ARM_REG_SP, 0x03007e00)
        self.clear = self.start = False
        self.u.hook_add(UC_HOOK_MEM_WRITE, self.write)
        self.u.hook_add(UC_HOOK_CODE, self.step)
        self.set16(SAMUS+0x16, 0x300 + role*0x100)
        self.set16(SAMUS+0x18, 0x53f)
        self.set16(SAMUS+0x12, 0x10 if not role else 0x20)
        self.u.mem_write(SAMUS+7, b"\x01")
    def set16(self,a,v): self.u.mem_write(a,struct.pack("<H",v))
    def get16(self,a): return struct.unpack("<H",self.u.mem_read(a,2))[0]
    def get32(self,a): return struct.unpack("<I",self.u.mem_read(a,4))[0]
    def write(self,u,access,a,size,v,_):
        if a==IF and v&0x80: self.clear=True
        if a==SIOCNT and v&0x80: self.start=True
    def step(self,u,a,size,_):
        if self.clear:
            self.set16(IF,0)
            self.clear=False
    def poll(self, connected, busy=False):
        self.set16(SIOCNT,0x6003 | (0x80 if busy else 0) | (8 if connected else 0) | (self.role<<4) | (self.role<<2))
        self.u.reg_write(UC_ARM_REG_LR,STOP)
        self.u.emu_start(POLL,STOP,count=20000)
        assert self.u.reg_read(UC_ARM_REG_PC)==STOP
    def snapshot(self):
        return tuple(self.get16(STATE+40+2*i) for i in range(4))

class Cable:
    """One poll per node per tick. A completion is read on the next poll."""

    def __init__(self):
        self.nodes = [Endpoint(0), Endpoint(1)]
        self.pending = None
        self.clock = 0

    def tick(self, connected=True, corrupt=False, *, drop=False, delay=0):
        """Delay a transfer by extra busy polls, or omit its completion entirely."""
        busy = self.pending is not None
        if (type(delay) is not int or delay < 0
                or sum(map(bool, (corrupt, drop, delay))) > 1
                or ((busy or not connected) and (corrupt or drop or delay))):
            raise ValueError("choose one fault on a fresh, connected transfer")
        self.clock += 1
        for node in reversed(self.nodes):
            node.poll(connected, busy and connected)
        host, guest = self.nodes
        if guest.start or host.start != (connected and not busy):
            raise AssertionError("unexpected SIO start")
        host.start = False
        sent = delivered = None
        if not connected:
            self.pending = None
            event = "disconnect"
        else:
            if busy:
                remaining, words = self.pending
                delay = remaining - 1
                event = "busy" if delay else "release"
            else:
                sent = [host.get16(SEND), guest.get16(SEND)]
                words = sent.copy()
                event = "transfer"
                if corrupt:
                    words[1] ^= 8
                    event = "corrupt"
                elif drop:
                    event = "drop"
                elif delay:
                    event = "delay"
            self.pending = (delay, words) if delay else None
            if not drop and not delay:
                delivered = words
                for node in self.nodes:
                    for i, word in enumerate(words + [0xffff, 0xffff]):
                        node.set16(IO + 0x120 + 2*i, word)
                    node.set16(IF, 0x80)
        return {
            "kind": "modeled-v4", "tick": self.clock, "event": event,
            "sent": sent, "delivered": delivered, "busy_left": delay,
            "timers": [n.get32(STATE+12) for n in self.nodes],
            "snapshots": [list(n.snapshot()) for n in self.nodes],
        }


def synthetic_trace():
    cable = Cable()
    faults = {14: {"drop": True}, 19: {"corrupt": True}, 24: {"delay": 3}}
    for tick in range(1, 181):
        if tick == 13:
            cable.nodes[0].set16(SAMUS+0x16, 0x410)
            cable.nodes[1].set16(SAMUS+0x16, 0x510)
        yield cable.tick(connected=not 41 <= tick <= 165, **faults.get(tick, {}))


class CoopTests(unittest.TestCase):
    def test_snapshot_and_reconnect(self):
        c=Cable()
        a,b=c.nodes
        for _ in range(12): c.tick()
        self.assertEqual(a.snapshot()[0]&0xfff,0x300) # player 2 separated at connection
        self.assertEqual(b.snapshot()[0]&0xfff,0x300)
        b.set16(SAMUS+0x16,0x490)
        b.u.mem_write(SAMUS+1,b"\x03")
        b.u.mem_write(SAMUS+0x22,b"\x04")
        for _ in range(8): c.tick()
        x,y,pose,check=a.snapshot()
        self.assertEqual(x&0xfff,0x490)
        self.assertEqual(y&0x7ff,0x53f)
        self.assertEqual(pose&63,3)
        self.assertEqual((pose>>6)&127,4)
        self.assertGreater(a.get32(STATE+12),0)
        for _ in range(130): c.tick(False)
        self.assertEqual(a.get32(STATE+12),0)
        for _ in range(12): c.tick()
        self.assertGreater(a.get32(STATE+12),0)
        self.assertEqual(a.snapshot()[0]&0xfff,0x490)

    def test_corruption_not_committed(self):
        c=Cable()
        for _ in range(12): c.tick()
        a,b=c.nodes
        old=a.snapshot()
        b.set16(SAMUS+0x16,0x510)
        # Corrupt only tag 1 each cycle, without changing framing.
        for _ in range(12):
            c.tick(corrupt=(b.get32(STATE+16)==0))
        self.assertEqual(a.snapshot(),old)

    def test_v4_patch_digest(self):
        digest = hashlib.sha256(make_ips(patch_records(4))).hexdigest()
        self.assertEqual(digest, "9740a42f8a5888c7cf695adecb4bb6982ca988a43cc4d835ba22e3cdb5aef842")

    def test_dropped_completion_retries_each_tag(self):
        for tag in range(4):
            with self.subTest(tag=tag):
                cable = Cable()
                for _ in range(12 + tag):
                    cable.tick()
                lost = cable.tick(drop=True)
                self.assertIsNone(lost["delivered"])
                self.assertEqual([w >> 14 for w in lost["sent"]], [tag, tag])
                self.assertEqual(cable.tick()["delivered"], lost["sent"])
                for _ in range(4 - tag):
                    result = cable.tick()
                self.assertEqual(result["timers"], [120, 120])

    def test_busy_preserves_frozen_snapshot(self):
        cable = Cable()
        host, guest = cable.nodes
        first = cable.tick(delay=2)
        guest.set16(SAMUS+0x16, 0x520)
        self.assertIsNone(first["delivered"])
        self.assertIsNone(cable.tick()["delivered"])
        self.assertEqual(cable.tick()["delivered"], first["sent"])
        for _ in range(3):
            cable.tick()
        self.assertEqual(host.snapshot(), (0, 0, 0, 0))
        cable.tick()
        self.assertEqual(host.snapshot()[0] & 0xfff, 0x400)
        for _ in range(4):
            cable.tick()
        self.assertEqual(host.snapshot()[0] & 0xfff, 0x520)

    def test_disconnect_cancels_pending_transfer(self):
        cable = Cable()
        cable.tick(delay=3)
        cable.tick(False)
        cable.nodes[1].set16(SAMUS+0x16, 0x540)
        for _ in range(5):
            row = cable.tick()
        self.assertEqual(row["snapshots"][0][0] & 0xfff, 0x540)

    def test_exact_timeout_in_polls(self):
        cable = Cable()
        for _ in range(5):
            row = cable.tick()
        self.assertEqual(row["timers"], [120, 120])
        for remaining in range(119, -1, -1):
            self.assertEqual(cable.tick(False)["timers"], [remaining, remaining])
        self.assertEqual(cable.tick(False)["timers"], [0, 0])

    def test_trace_replay_and_recovery(self):
        rows = list(synthetic_trace())
        self.assertEqual(json.loads(json.dumps(rows)), list(synthetic_trace()))
        self.assertEqual(rows[18]["sent"][1] ^ rows[18]["delivered"][1], 8)
        self.assertEqual(rows[23]["sent"], rows[26]["delivered"])
        self.assertEqual(rows[164]["timers"], [0, 0])
        self.assertGreater(min(rows[-1]["timers"]), 0)
        self.assertEqual([s[0] & 0xfff for s in rows[-1]["snapshots"]], [0x510, 0x410])


if __name__ == "__main__":
    for row in synthetic_trace():
        print(json.dumps(row, sort_keys=True))
