"""Execute the actual compiled ARM arena routines with a modeled SIO cable.

These tests do NOT emulate the native gameplay engine or claim real cable
interoperability. Native projectile slots are synthetic, representative inputs.
"""
import struct
import unittest
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UC_HOOK_MEM_WRITE, UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_LR, UC_ARM_REG_SP
from arena.arena_build import ADDR, HOOKS, assemble
from build import make_ips, patch_records

IO=0x04000000
STATE=0x03006000
SAMUS=0x03001244
STATUS=0x03001310
SHOTS=0x03000960
IF=IO+0x202
SIOCNT=IO+0x128
SEND=IO+0x12a
STOP=0x03007000
CODE=assemble()[-1][1]
MARKER=CODE.rindex(struct.pack("<I",0x41524e35))
POLL,FRAME,CRC,SCAN,DRAW=struct.unpack_from("<5I",CODE,MARKER+4+4*len(HOOKS))

class Node:
    def __init__(self,role,x):
        self.role=role
        self.u=Uc(UC_ARCH_ARM, UC_MODE_ARM)
        for a,n in [(ADDR,0x4000),(0x03000000,0x8000),(IO,0x1000)]:
            self.u.mem_map(a,n)
        self.u.mem_write(ADDR,CODE)
        self.u.reg_write(UC_ARM_REG_SP,0x03007e00)
        self.clear=self.start=False
        self.u.hook_add(UC_HOOK_MEM_WRITE,self.write)
        self.u.hook_add(UC_HOOK_CODE,self.step)
        self.set16(SAMUS+0x16,x)
        self.set16(SAMUS+0x18,0x53f)
        self.set16(SAMUS+0x12,0x10 if role else 0x20)
        self.set8(SAMUS+7,1)
        self.u.mem_write(STATUS,struct.pack("<4H",199,199,30,30))
    def set8(self,a,v):self.u.mem_write(a,bytes([v]))
    def set16(self,a,v):self.u.mem_write(a,struct.pack("<H",v))
    def set32(self,a,v):self.u.mem_write(a,struct.pack("<I",v))
    def g8(self,a):return self.u.mem_read(a,1)[0]
    def g16(self,a):return struct.unpack("<H",self.u.mem_read(a,2))[0]
    def g32(self,a):return struct.unpack("<I",self.u.mem_read(a,4))[0]
    def write(self,u,access,a,size,v,_):
        if a==IF and v&0x80:self.clear=True
        if a==SIOCNT and v&0x80:self.start=True
    def step(self,u,a,size,_):
        if self.clear:
            self.set16(IF,0)
            self.clear=False
    def run(self,addr):
        self.u.reg_write(UC_ARM_REG_LR,STOP)
        self.u.emu_start(addr,STOP,count=100000)
        assert self.u.reg_read(UC_ARM_REG_PC)==STOP,hex(self.u.reg_read(UC_ARM_REG_PC))
    def poll(self,connected=True):
        self.set16(SIOCNT,0x6003|(8 if connected else 0)|(self.role<<4)|(self.role<<2))
        self.run(POLL)
    def frame(self):self.run(FRAME)
    def shot(self,slot,x,y,kind=1,aim=1,flags=0x43,age=1,part=0):
        blob=bytearray(32)
        blob[0]=flags
        struct.pack_into("<HH",blob,8,y,x)
        blob[15]=kind
        blob[16]=aim
        blob[19]=part
        blob[30]=age
        self.u.mem_write(SHOTS+slot*32,bytes(blob))
    def clear_shot(self,slot):self.set8(SHOTS+slot*32,0)

class Cable:
    def __init__(self):
        self.nodes=[Node(0,0x300),Node(1,0x700)]
        self.exchanges=0
    def tick(self,connected=True,corrupt=False,polls=1):
        for node in self.nodes:node.frame()
        for _ in range(polls):
            for node in reversed(self.nodes):node.poll(connected)
            a,b=self.nodes
            assert not b.start
            if connected and a.start:
                words=[a.g16(SEND),b.g16(SEND)]
                if corrupt:words[0]^=8
                for node in self.nodes:
                    for i,word in enumerate(words+[0xffff,0xffff]):
                        node.set16(IO+0x120+2*i,word)
                    node.set16(IF,0x80)
                self.exchanges+=1
            a.start=False
    def advance(self,n,**kwargs):
        for _ in range(n):self.tick(**kwargs)

class ArenaTests(unittest.TestCase):
    def connect(self):
        c=Cable()
        c.advance(16)
        self.assertTrue(all(n.g32(STATE+12)>0 for n in c.nodes))
        return c
    def test_v4_unchanged_and_v5_bounded(self):
        import hashlib
        self.assertEqual(hashlib.sha256(make_ips(patch_records(4))).hexdigest(),
            "9740a42f8a5888c7cf695adecb4bb6982ca988a43cc4d835ba22e3cdb5aef842")
        used=set()
        for offset,data in patch_records(5):
            self.assertGreaterEqual(offset,0)
            self.assertLessEqual(offset+len(data),0x800000)
            new=set(range(offset,offset+len(data)))
            self.assertFalse(used&new)
            used|=new
    def test_pose_interpolated_and_disconnect_is_frame_based(self):
        c=self.connect();a,b=c.nodes
        old=a.g32(STATE+0x38)
        self.assertEqual(old,0x700)
        b.set16(SAMUS+0x16,old+96)
        positions=[]
        for _ in range(16):
            c.tick()
            positions.append(a.g32(STATE+0x38))
        self.assertTrue(any(old<p<old+96 for p in positions),positions)
        self.assertEqual(positions[-1],old+96)
        self.assertEqual(positions,sorted(positions))
        c.advance(50,connected=False,polls=3)
        self.assertGreater(a.g32(STATE+12),0)
        c.advance(80,connected=False,polls=3)
        self.assertEqual(a.g32(STATE+12),0)
        self.assertEqual(a.g32(STATE+0x34),0)
        c.advance(20,polls=2)
        self.assertGreater(a.g32(STATE+12),0)
    def test_projectile_sample_render_and_remove(self):
        c=self.connect();a,b=c.nodes
        a.shot(3,0x450,0x4ec)
        c.advance(16)
        r=STATE+0x580+3*16
        self.assertGreater(b.g8(r+12),0)
        self.assertEqual(b.g8(r+13),1)
        x=b.g32(r)
        c.tick()
        self.assertGreater(b.g32(r),x)
        b.set8(0x030011ee,0)
        # Camera centered within this projectile's visibility.
        b.set16(0x03001228,0x300)
        b.set16(0x0300122a,0x300)
        b.run(DRAW)
        self.assertGreater(b.g8(0x030011ee),0)
        self.assertEqual(b.g16(0x03000de8+4),0xf7f0)
        a.clear_shot(3)
        c.advance(20)
        self.assertEqual(b.g8(r+12),0)
    def test_damage_accumulates_once_even_if_packets_lost(self):
        c=self.connect();a,b=c.nodes
        a.shot(0,0x700,0x4ec)
        c.advance(16,corrupt=True)
        self.assertEqual(a.g32(STATE+0x40),3)
        self.assertEqual(b.g16(STATUS),199)
        c.advance(16)
        self.assertEqual(b.g16(STATUS),187)
        self.assertEqual(b.g32(STATE+0x6c),3)
        c.advance(24)
        self.assertEqual(b.g16(STATUS),187)
        a.clear_shot(0)
        c.advance(12)
        a.shot(0,0x700,0x4ec,kind=6)
        c.advance(16)
        self.assertEqual(b.g16(STATUS),155)
        self.assertEqual(b.g32(STATE+0x6c),11)
        # In the same room, the other peer may independently deal damage.
        b.shot(2,0x300,0x4ec,kind=10,flags=0x13)
        c.advance(16)
        self.assertEqual(a.g16(STATUS),175)
    def test_bomb_fuse_and_ko_recovery(self):
        c=self.connect();a,b=c.nodes
        b.set16(STATUS,4)
        b.set16(STATUS+4,5)
        a.shot(0,0x700,0x540,kind=16,aim=0,flags=0x4b,age=20)
        c.advance(16)
        self.assertEqual(a.g32(STATE+0x40),0)
        a.shot(0,0x700,0x540,kind=16,aim=0,flags=0x4f,age=1)
        c.advance(16)
        self.assertEqual(b.g32(STATE+0x58),1)
        self.assertEqual(b.g16(STATUS),199)
        self.assertEqual(b.g16(STATUS+4),30)
        self.assertGreater(b.g32(STATE+0x54),0)
        self.assertEqual(b.g16(SAMUS+0x16),0x300)
    def test_pose_and_projectile_packets_while_both_active(self):
        c=self.connect();a,b=c.nodes
        for i,(kind,flags) in enumerate([(1,0x43),(6,0x43),(10,0x53),(16,0x4b)]):
            a.shot(i,0x400+i*32,0x4e0,kind=kind,flags=flags,age=5)
            b.shot(i,0x600+i*32,0x400,kind=kind,flags=flags,age=5)
        c.advance(72,polls=2)
        for node in c.nodes:
            self.assertGreater(node.g32(STATE+0x64),8)
            self.assertGreater(node.g32(STATE+0x68),8)
            for i in range(4):
                self.assertGreater(node.g8(STATE+0x580+i*16+12),0)
                self.assertEqual(node.g8(STATE+0x580+i*16+13),i+1)

    def test_frozen_payload_and_protocol_incompatibility(self):
        c=self.connect();a,b=c.nodes
        # No transfer: a prepared tag-0 payload must not be resampled.
        a.set32(STATE+16,0)
        a.set32(STATE+0x84,0)
        a.set16(IF,0)
        a.poll(False)
        initial=bytes(a.u.mem_read(STATE+24,8))
        a.set16(SAMUS+0x16,0x555)
        for _ in range(6):a.poll(False)
        self.assertEqual(bytes(a.u.mem_read(STATE+24,8)),initial)
        # The v4 and v5 middle tags are intentionally incompatible.
        from test_coop import Endpoint as OldNode
        old=OldNode(1)
        new=Node(0,0x300)
        for _ in range(80):
            new.frame()
            old.poll(True)
            new.poll(True)
            if new.start:
                words=[new.g16(SEND),old.get16(SEND)]
                for i,word in enumerate(words+[0xffff,0xffff]):
                    new.set16(IO+0x120+2*i,word)
                    old.set16(IO+0x120+2*i,word)
                new.set16(IF,0x80)
                old.set16(IF,0x80)
            new.start=False
        self.assertEqual(new.g32(STATE+12),0)
        self.assertEqual(old.get32(STATE+12),0)
    def test_counter_wrap_is_not_duplicate_damage(self):
        c=self.connect();a,b=c.nodes
        # Synchronize the baseline near wrap without charging the peer.
        a.set32(STATE+0x40,62)
        # Receiver will discard the backward jump as out of half-range.
        c.advance(12)
        self.assertEqual(b.g32(STATE+0x44),62)
        self.assertEqual(b.g16(STATUS),199)
        a.shot(0,0x700,0x4ec)
        c.advance(20)
        self.assertEqual(a.g32(STATE+0x40),1)
        self.assertEqual(b.g16(STATUS),187)
        c.advance(20)
        self.assertEqual(b.g16(STATUS),187)

if __name__=="__main__":unittest.main()
