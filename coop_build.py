"""Build the native engine co-op hooks, without copying game data."""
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
    (0xe38a,"vblank_hook"),
]

# Half-open file ranges. The frozen v4 release grants no implicit expansion.
# Keep these independent of computed output sizes so growth fails closed.
V4_REGIONS = (
    (0x123D2, 0x123D4),    # recovery
    (0x28D2AC, 0x28D2B4),  # starting stats
    (0x28D2B6, 0x28D2B7),  # beam flags
    (0x87708, 0x87710),    # intro entry
    (0x79ED00, 0x79ED38),  # intro body
    (0x258568, 0x2585B8),  # interworking veneers
    (0x7A0000, 0x7A0B50),  # ARM code, literals and dispatch table
) + tuple((offset, offset + 4) for offset in (
    0x9E5D4, 0x9E6BC, 0xE510, 0x64B9A, 0x64BAE,
    0x645CA, 0xE588, 0xDD26, 0xDF30, 0xE38A,
))


def validate_v4_layout(records, rom_size):
    """Require exactly one write per reservation before emitting either format."""
    previous_end = 0
    for start, end in sorted(V4_REGIONS):
        if not previous_end <= start < end <= rom_size:
            raise ValueError(f"Overlapping or out-of-bounds v4 region at {start:#x}")
        previous_end = end
    expected = dict(V4_REGIONS)
    for offset, data in records:
        if expected.pop(offset, None) != offset + len(data):
            raise ValueError(f"Unexpected, duplicate or resized v4 write at {offset:#x}")
    if expected:
        raise ValueError(f"Missing v4 write at {min(expected):#x}")


def assemble():
    source=Path(__file__).with_name("coop.s").read_text()
    source="\n".join(line.split(";")[0] for line in source.splitlines())
    source=re.sub(r"(?m)^\s*call (0x[0-9a-fA-F]+)\s*$",r"    ldr ip, =\1\n    mov lr, pc\n    bx ip",source)
    source+="\n.align 4\n.word 0x434F4F34, "+", ".join(label for _,label in HOOKS)+", link_poll"+"\n.ltorg\n"
    code=bytes(Ks(KS_ARCH_ARM,KS_MODE_ARM).asm(source,ADDR)[0])
    marker=code.rindex(struct.pack("<I",0x434F4F34))
    addresses=struct.unpack_from("<"+"I"*len(HOOKS),code,marker+4)
    cave=bytearray()
    records=[]
    for (offset,label),target in zip(HOOKS,addresses):
        veneer=CAVE+len(cave)
        delta=veneer-offset-4
        if not -0x400000 <= delta < 0x400000 or delta % 2 or offset % 2 or veneer % 4:
            raise ValueError(f"Invalid Thumb branch or veneer for {label}")
        if target % 4 or not ADDR <= target < ADDR + marker:
            raise ValueError(f"Invalid ARM target for {label}")
        records.append((offset,struct.pack("<HH",0xf000|((delta>>12)&2047),0xf800|((delta>>1)&2047))))
        cave+=bytes.fromhex("004b1847")+struct.pack("<I",target)
    records.extend([(CAVE,bytes(cave)),(ADDR-0x08000000,code)])
    return records
