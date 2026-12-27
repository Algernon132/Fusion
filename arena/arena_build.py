"""Build the isolated PvP arena hooks, without copying game data."""
import re
import struct
from pathlib import Path
from keystone import Ks, KS_ARCH_ARM, KS_MODE_ARM
ADDR=0x087A0000
CAVE=0x258568
HOOKS=[
    (0x9e5d4,"menu_init"),
    (0x9e6bc,"menu_input"),
    (0xe510,"init_samus"),
    (0x64b9a,"initial_abilities"),
    (0x64bae,"skip_save"),
    (0x645ca,"room_reset"),
    (0xe588,"sprite_load"),
    (0xdd26,"early_tick"),
    (0xdf30,"draw_hook"),
    (0xdf10,"projectile_tick_hook"),
    (0xe38a,"vblank_hook"),
]
def assemble():
    source=Path(__file__).with_name("arena.s").read_text()
    source="\n".join(line.split(";")[0] for line in source.splitlines())
    source=re.sub(r"(?m)^\s*call (0x[0-9a-fA-F]+)\s*$",r"    ldr ip, =\1\n    mov lr, pc\n    bx ip",source)
    source+="\n.align 4\n.word 0x41524e35, "+", ".join(label for _,label in HOOKS)+", link_poll, arena_frame, arena_crc, arena_scan, arena_draw_projectiles"+"\n.ltorg\n"
    code=bytes(Ks(KS_ARCH_ARM,KS_MODE_ARM).asm(source,ADDR)[0])
    marker=code.rindex(struct.pack("<I",0x41524e35))
    addresses=struct.unpack_from("<"+"I"*len(HOOKS),code,marker+4)
    cave=bytearray()
    records=[]
    for (offset,label),target in zip(HOOKS,addresses):
        veneer=CAVE+len(cave)
        delta=veneer-offset-4
        assert -0x400000<=delta<0x400000 and delta%2==0
        records.append((offset,struct.pack("<HH",0xf000|((delta>>12)&2047),0xf800|((delta>>1)&2047))))
        cave+=bytes.fromhex("004b1847")+struct.pack("<I",target)
    records.extend([(CAVE,bytes(cave)),(ADDR-0x08000000,code)])
    return records
