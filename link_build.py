"""Assemble the isolated link arena using Keystone (ARM7TDMI ARM state)."""
from pathlib import Path
import re
from keystone import Ks, KS_ARCH_ARM, KS_MODE_ARM
import struct

ADDR = 0x0879F000
# 5x7 uppercase typeface, blank and punctuation. Each digit is a 5-bit row.
GLYPHS = {
    "A":[14,17,17,31,17,17,17], "B":[30,17,17,30,17,17,30],
    "C":[14,17,16,16,16,17,14], "D":[30,17,17,17,17,17,30],
    "E":[31,16,16,30,16,16,31], "F":[31,16,16,30,16,16,16],
    "G":[14,17,16,23,17,17,15], "H":[17,17,17,31,17,17,17],
    "I":[31,4,4,4,4,4,31], "J":[7,2,2,2,18,18,12],
    "K":[17,18,20,24,20,18,17], "L":[16,16,16,16,16,16,31],
    "M":[17,27,21,21,17,17,17], "N":[17,25,21,19,17,17,17],
    "O":[14,17,17,17,17,17,14], "P":[30,17,17,30,16,16,16],
    "Q":[14,17,17,17,21,18,13], "R":[30,17,17,30,20,18,17],
    "S":[15,16,16,14,1,1,30], "T":[31,4,4,4,4,4,4],
    "U":[17,17,17,17,17,17,14], "V":[17,17,17,17,17,10,4],
    "W":[17,17,17,21,21,21,10], "X":[17,17,10,4,10,17,17],
    "Y":[17,17,10,4,4,4,4], "Z":[31,1,2,4,8,16,31],
    "2":[14,17,1,2,4,8,31], ">":[16,8,4,2,4,8,16],
    "-":[0,0,0,31,0,0,0], "/":[1,1,2,4,8,16,16],
}

def font():
    result = bytearray()
    for i in range(32,96):
        rows=GLYPHS.get(chr(i),[0]*7)+[0]
        for row in rows:
            pixels=[0]+[int(bool(row & (16>>j))) for j in range(5)]+[0,0]
            result.extend(pixels[j] | (pixels[j+1]<<4) for j in range(0,8,2))
    return bytes(result)

def assemble():
    source=Path(__file__).with_name("link_mode.s").read_text()
    source="\n".join(line.split(";")[0] for line in source.splitlines())
    source += "\n.byte " + ",".join(str(n) for n in font()) + "\n"
    source += "\n.align 4\n.word 0x4c4e4b33, link_loop, wait_vblank, link_enter\n"
    code=bytes(Ks(KS_ARCH_ARM,KS_MODE_ARM).asm(source,ADDR)[0])
    branch=struct.pack("<I",0xea000000|(((ADDR-0x08000008)//4)&0xffffff))
    return [(0,branch),(ADDR-0x08000000,code)]
