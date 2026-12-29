"""Build the native engine co-op hooks, without copying game data."""
import re
import struct
from pathlib import Path
from keystone import Ks, KS_ARCH_ARM, KS_MODE_ARM
ADDR=0x087A0000
CAVE=0x258568
V5_EXT_ADDR=0x087A1000
V5_EXT_OFFSET=V5_EXT_ADDR-0x08000000
V5_EXT_CAPACITY=0x8000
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
    _validate_layout(records, rom_size, V4_REGIONS)


def _validate_layout(records, rom_size, regions):
    """Require exactly one write per reservation before emitting either format."""
    previous_end = 0
    for start, end in sorted(regions):
        if not previous_end <= start < end <= rom_size:
            raise ValueError(f"Overlapping or out-of-bounds v4 region at {start:#x}")
        previous_end = end
    expected = dict(regions)
    for offset, data in records:
        if expected.pop(offset, None) != offset + len(data):
            raise ValueError(f"Unexpected, duplicate or resized v4 write at {offset:#x}")
    if expected:
        raise ValueError(f"Missing v4 write at {min(expected):#x}")


def validate_v5_layout(records, rom_size, *, vanilla_stats=False):
    extension = [(offset, data) for offset, data in records
                 if offset == V5_EXT_OFFSET]
    if len(extension) != 1 or not 0 < len(extension[0][1]) <= V5_EXT_CAPACITY:
        raise ValueError("Invalid v5 extension reservation")
    if V5_EXT_OFFSET + len(extension[0][1]) > rom_size:
        raise ValueError("V5 extension exceeds the supported ROM")
    regions = V4_REGIONS
    if vanilla_stats:
        legacy = {0x123D2, 0x28D2AC, 0x28D2B6}
        regions = tuple(region for region in regions if region[0] not in legacy)
    _validate_layout(
        [(offset, data) for offset, data in records
         if offset != V5_EXT_OFFSET],
        rom_size, regions,
    )


def _v5_base_source(source):
    start = source.index("; V4_LINK_POLL_BEGIN")
    end = source.index("; V4_LINK_POLL_END", start)
    source = (
        source[:start]
        + "link_prepare:\n    mov r3,#0\n    b link_enter\n"
        + "link_poll:\n    mov r3,#1\n"
        + f"link_enter:\n    ldr ip, =0x{V5_EXT_ADDR:08x}\n    bx ip\n"
        + source[end + len("; V4_LINK_POLL_END"):]
    )
    early_start = source.index("early_poll:")
    early_end = source.index("early_done:", early_start)
    if "    bl link_poll" not in source[early_start:early_end]:
        raise ValueError("Missing v4 early link poll")
    draw_poll = "draw_poll:\n    bl link_poll\n"
    if source.count(draw_poll) != 1:
        raise ValueError("Missing v4 draw-hook link poll")
    # Both sites consume serial completions. Only the early tick may start
    # a new transfer. The draw hook prepares the next outbound word.
    source = source.replace(draw_poll, "draw_poll:\n    bl link_prepare\n", 1)
    render_gate = (
        "    ldr r0,[r4,#12]\n"
        "    cmp r0,#0\n"
        "    beq draw_poll"
    )
    if render_gate not in source:
        raise ValueError("Missing remote render timeout gate")
    source = source.replace(
        render_gate,
        render_gate + "\n"
        "    ldr r1,[r4,#0x40]\n"
        ".if DESKTOP\n"
        "    cmp r1,#0\n"
        "    ldreq r1,[r4,#0x6f8]\n"
        ".endif\n"
        "    cmp r1,#0\n"
        "    beq draw_poll",
        1,
    )
    remote_state = (
        "    ldrh r6,[r4,#40]\n"
        "    ldrh r7,[r4,#42]\n"
        "    ldrh r8,[r4,#44]"
    )
    if remote_state not in source:
        raise ValueError("Missing remote render state")
    source = source.replace(remote_state, remote_state + "\n    bl smooth_remote", 1)
    source += """
smooth_remote:
.if DESKTOP
    ; Renderer-only override. Never alter the serial decoder's live slots.
    add r10,r4,#0x6f0
    ldr r0,[r10,#8]
    cmp r0,#0
    beq desktop_linked
    ldr r1,[r4,#0x6d4]
    cmp r1,#0
    bne desktop_linked
    ldr r1,[r4,#0x6d0]
    mov r1,r1,lsl #16
    mov r1,r1,lsr #16
    ldrh r2,[r10,#6]
    cmp r1,r2
    bne desktop_linked
    ldrh r6,[r10]
    ldrh r7,[r10,#2]
    ldrh r8,[r10,#4]
    str r0,[r10,#12]
    bic r1,r6,#0xf000
    str r1,[r4,#0x50]
    mov r0,#0
    str r0,[r10,#8]
    str r0,[r4,#0x58]
    bx lr
desktop_linked:
.endif
    mov r0,r6,lsl #20
    mov r0,r0,lsr #20
.if V10
    mov r1,r7,lsl #20
    mov r1,r1,lsr #20
    orr r1,r1,#15
.else
    mov r1,r7,lsl #21
    mov r1,r1,lsr #21
.endif
.if V6
    ; The flat chamber floor is at 0x53f. Restore the dropped low bits
    ; here only, leaving the received position and air motion unchanged.
    mov r2,r1,lsr #3
    cmp r2,#167
    orreq r1,r1,#7
.endif
    ldr r2,[r4,#0x50]
    ldr r3,[r4,#0x54]
    ldr r10,[r4,#0x58]
    cmp r10,#0
    beq smooth_remote_init
    sub r10,r0,r2
    cmp r10,#0
    beq smooth_remote_x_done
    movgt r10,r10,lsr #1
    movlt r10,r10,asr #1
    cmp r10,#0
    moveq r10,#1
    add r2,r2,r10
smooth_remote_x_done:
    sub r10,r1,r3
    cmp r10,#0
    beq smooth_remote_y_done
    movgt r10,r10,lsr #1
    movlt r10,r10,asr #1
    cmp r10,#0
    moveq r10,#1
    add r3,r3,r10
smooth_remote_y_done:
    b smooth_remote_store
smooth_remote_init:
    mov r2,r0
    mov r3,r1
    mov r10,#1
    str r10,[r4,#0x58]
smooth_remote_store:
    str r2,[r4,#0x50]
    str r3,[r4,#0x54]
    mov r6,r6,lsr #12
    mov r6,r6,lsl #12
    orr r6,r6,r2
.if V10
    mov r7,r7,lsr #12
    mov r7,r7,lsl #12
.else
    mov r7,r7,lsr #11
    mov r7,r7,lsl #11
.endif
    orr r7,r7,r3
    bx lr
"""
    return source


def assemble(version=4, rom=None, *, desktop=False):
    if version not in (4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16):
        raise ValueError("Unknown cooperative runtime")
    source=Path(__file__).with_name("coop.s").read_text()
    if version >= 5:
        source = _v5_base_source(source)
    if version == 6:
        source += "\n" + Path(__file__).with_name("badge.s").read_text()
    flags = f".equ DESKTOP,{int(desktop)}\n.equ V16,{int(version == 16)}\n.equ V14,{int(version == 14)}\n.equ V14_BASE,{int(version >= 14)}\n.equ V13,{int(version >= 13)}\n.equ V12,{int(version >= 12)}\n.equ V11,{int(version >= 11)}\n.equ V10,{int(version >= 10)}\n.equ V9,{int(version == 9)}\n.equ V8,{int(version >= 8)}\n.equ V7,{int(version >= 7)}\n.equ V6,{int(version >= 6)}\n.equ V15,{int(version >= 15)}\n"
    source=flags+"\n".join(line.split(";")[0] for line in source.splitlines())
    source=re.sub(r"(?m)^\s*call (0x[0-9a-fA-F]+)\s*$",r"    ldr ip, =\1\n    mov lr, pc\n    bx ip",source)
    poll_labels = ", link_poll, link_prepare" if version >= 5 else ", link_poll"
    source+="\n.align 4\n.word 0x434F4F34, "+", ".join(label for _,label in HOOKS)+poll_labels+"\n.ltorg\n"
    code=bytes(Ks(KS_ARCH_ARM,KS_MODE_ARM).asm(source,ADDR)[0])
    marker=code.rindex(struct.pack("<I",0x434F4F34))
    if version >= 5:
        if len(code) > 0xB50:
            raise ValueError("V5 base runtime exceeds the reviewed code reservation")
        code += b"\xff" * (0xB50 - len(code))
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
    if version >= 5:
        link_source = Path(__file__).with_name("coop_v5.s").read_text()
        if version >= 7:
            link_source += "\n.ltorg\n" + Path(__file__).with_name("combat.s").read_text()
            link_source += "\n" + Path(__file__).with_name("badge.s").read_text()
        if version >= 8:
            link_source += "\n.ltorg\n" + Path(__file__).with_name("sentinel.s").read_text()
        if version == 9:
            link_source += "\n.ltorg\n" + Path(__file__).with_name("waves.s").read_text()
        if version >= 10:
            route_file = "campaign.s" if version >= 15 else (
                "journey.s" if version >= 13 else "route.s"
            )
            link_source += "\n.ltorg\n" + Path(__file__).with_name(route_file).read_text()
        if version >= 13:
            link_source += "\n.ltorg\n" + Path(__file__).with_name("encounter.s").read_text()
        if version == 16:
            link_source += "\n.ltorg\n" + Path(__file__).with_name("burst.s").read_text()
        if version >= 15:
            from campaign_route import assembly, native_room_table
            if rom is None:
                raise ValueError("v15 requires a local door table")
            link_source = f".equ ROOM_LAST,{len(native_room_table(desktop=desktop))-1}\n" + link_source + assembly(rom, desktop=desktop)
        link_source = flags + "\n".join(line.split(";")[0] for line in link_source.splitlines())
        link_code = bytes(Ks(KS_ARCH_ARM, KS_MODE_ARM).asm(link_source, V5_EXT_ADDR)[0])
        records.append((V5_EXT_OFFSET, link_code))
    return records
