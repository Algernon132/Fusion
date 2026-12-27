"""Optional local check of pre-patch Thumb BL destinations. See docs/engine-contract.md."""
import argparse
import hashlib
from pathlib import Path
import struct

from build import BASE_SHA1, BASE_SIZE
from coop_build import HOOKS
from test_engine import NATIVE, ROM


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rom", type=Path)
    args = parser.parse_args()
    image = args.rom.read_bytes()
    if len(image) != BASE_SIZE or hashlib.sha1(image).hexdigest() != BASE_SHA1:
        parser.error("Expected the clean supported US input")
    for offset, name in HOOKS:
        high, low = struct.unpack_from("<HH", image, offset)
        if high >> 11 != 0x1E or low >> 11 != 0x1F:
            parser.error(f"{name}: expected Thumb BL")
        delta = ((high & 0x7FF) << 12) | ((low & 0x7FF) << 1)
        if delta & (1 << 22):
            delta -= 1 << 23
        if ROM + offset + 4 + delta != NATIVE[name] & ~1:
            parser.error(f"{name}: native destination mismatch")
    print(f"PASS: {len(HOOKS)} native calls match the v4 wrapper targets")


if __name__ == "__main__":
    main()
