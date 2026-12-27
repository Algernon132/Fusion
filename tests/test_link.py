"""Exercise the compiled ARM link loop with two modeled SIO endpoints.

The cable model supplies GBA register values, exchanges 16-bit words and
raises the serial interrupt flag. It is not a hardware or emulator link test.
"""
import struct
import unittest
from link_build import ADDR, assemble
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UC_HOOK_CODE, UC_HOOK_MEM_WRITE
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_LR, UC_ARM_REG_SP, UC_ARM_REG_R10, UC_ARM_REG_R11

IO=0x04000000
STATE=0x02008000
SIOCNT=IO+0x128
SEND=IO+0x12a
IF=IO+0x202

class Node:
    def __init__(self, ident):
        code=assemble()[1][1]
        pos=code.index(struct.pack("<I",0x4c4e4b33))
        self.loop,self.vblank,self.enter=struct.unpack_from("<3I",code,pos+4)
        self.id=ident
        self.u=Uc(UC_ARCH_ARM,UC_MODE_ARM)
        for address,size in [(0x0879f000,0x4000),(0x02000000,0x40000),(0x03000000,0x8000),(IO,0x1000),(0x06000000,0x18000),(0x07000000,0x1000)]:
            self.u.mem_map(address,size)
        self.u.mem_write(ADDR,code)
        self.u.reg_write(UC_ARM_REG_SP,0x03007e00)
        self.u.reg_write(UC_ARM_REG_R10,IO)
        self.u.reg_write(UC_ARM_REG_R11,STATE)
        self.set32(STATE,48)
        self.pending=False
        self.clearif=False
        self.attached=False
        self.u.hook_add(UC_HOOK_CODE,self.code)
        self.u.hook_add(UC_HOOK_MEM_WRITE,self.write)

    def set32(self,a,v): self.u.mem_write(a,struct.pack("<I",v))
    def set16(self,a,v): self.u.mem_write(a,struct.pack("<H",v))
    def get16(self,a): return struct.unpack("<H",self.u.mem_read(a,2))[0]
    def get32(self,a): return struct.unpack("<I",self.u.mem_read(a,4))[0]
    def code(self,u,a,size,_):
        if self.clearif:
            self.set16(IF,0)
            self.clearif=False
        if a==self.vblank:
            u.reg_write(UC_ARM_REG_PC,u.reg_read(UC_ARM_REG_LR))
        if a==self.loop:
            if self.started: u.emu_stop()
            self.started=True
    def write(self,u,access,a,size,v,_):
        if a==IF and v&0x80: self.clearif=True
        if a==SIOCNT and v&0x80: self.pending=True
    def frame(self,keys=0):
        self.set16(IO+0x130,0x3ff^keys)
        self.set16(SIOCNT,0x6003 | (8 if self.attached else 0) | (4 if self.id else 0) | self.id<<4)
        self.started=False
        self.u.emu_start(self.loop,0,count=100000)
        if self.u.reg_read(UC_ARM_REG_PC)!=self.loop:
            raise AssertionError("link loop did not return")
    def state(self,i):return self.get32(STATE+4*i)

class Cable:
    def __init__(self):
        self.nodes=[Node(0),Node(1)]
    def frame(self,keys=(0,0),attached=True):
        for n,k in zip(reversed(self.nodes),reversed(keys)):
            n.attached=attached
            n.frame(k)
        host,child=self.nodes
        if attached and host.pending:
            send=[n.get16(SEND) for n in self.nodes]
            for n in self.nodes:
                for i,x in enumerate(send+[0xffff,0xffff]):
                    n.set16(IO+0x120+i*2,x)
                n.set16(IF,0x80)
        host.pending=False
        assert not child.pending,"Child must not initiate transfers"

class LinkTests(unittest.TestCase):
    def test_link_movement_and_disconnect(self):
        c=Cable()
        for _ in range(4):c.frame(attached=False)
        self.assertEqual([n.state(7) for n in c.nodes],[0,0])
        for _ in range(4):c.frame()
        a,b=c.nodes
        self.assertEqual([n.state(7) for n in c.nodes],[1,1])
        self.assertEqual([n.state(0) for n in c.nodes],[48,176])
        for _ in range(12):c.frame((0x10,0x20))
        self.assertEqual([n.state(0) for n in c.nodes],[72,152])
        c.frame()
        self.assertEqual(a.state(5)&255,152)
        self.assertEqual(b.state(5)&255,72)
        c.frame((1,0))
        c.frame()
        self.assertGreater(a.state(1),0)
        self.assertGreater((b.state(5)>>8)&63,0)
        # Both OAM banks are populated while linked.
        self.assertFalse(a.get16(0x07000000)&0x200)
        self.assertFalse(a.get16(0x07000030)&0x200)
        for _ in range(92):c.frame(attached=False)
        self.assertEqual([n.state(7) for n in c.nodes],[0,0])
        self.assertEqual(a.get16(0x07000000),0x200)
        for _ in range(4):c.frame()
        self.assertEqual([n.state(7) for n in c.nodes],[1,1])

if __name__=="__main__":
    unittest.main()
