"""Run the v4 packet code on two modeled ARM7 SIO endpoints.

Tests deliberately model the link registers rather than claiming to run
a hardware link. Native physics and rendering are smoke-tested separately.
"""
import struct
import unittest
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
    def poll(self,connected):
        self.set16(SIOCNT,0x6003 | (8 if connected else 0) | (self.role<<4) | (self.role<<2))
        self.u.reg_write(UC_ARM_REG_LR,STOP)
        self.u.emu_start(POLL,STOP,count=20000)
        assert self.u.reg_read(UC_ARM_REG_PC)==STOP
    def snapshot(self):
        return tuple(self.get16(STATE+40+2*i) for i in range(4))

class Cable:
    def __init__(self):
        self.nodes = [Endpoint(0), Endpoint(1)]
    def tick(self,connected=True,corrupt=False):
        for n in reversed(self.nodes):
            n.poll(connected)
        a,b=self.nodes
        assert not b.start
        if connected and a.start:
            words=[a.get16(SEND),b.get16(SEND)]
            if corrupt: words[1]^=8
            for n in self.nodes:
                for i,w in enumerate(words+[0xffff,0xffff]):
                    n.set16(IO+0x120+2*i,w)
                n.set16(IF,0x80)
        a.start=False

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
