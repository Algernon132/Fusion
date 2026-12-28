"""Build Overdrive releases from a locally supplied, verified US ROM."""
import argparse
import hashlib
from pathlib import Path
import struct

BASE_SHA1 = "ca33f4348c2c05dd330d37b97e2c5a69531dfe87"
BASE_SIZE = 8 * 1024 * 1024
DEFAULT_VERSION = 15
VERSIONS = range(1, 17)

def words(*values):
    return struct.pack("<" + "I" * len(values), *values)

def patch_records(version, rom=None, *, desktop=False):
    if desktop and version != 16:
        raise ValueError("Desktop poses require v16")
    # Offsets are relative to the ROM file, not the GBA memory map.
    records = [
        (0x28D2AC, struct.pack("<4H", 199, 199, 30, 30)),
        (0x28D2B6, bytes([3])),
        (0x123D2, bytes.fromhex("c00b")),  # Double energy recovery.
    ]
    if version == 1:
        return records
    if version not in VERSIONS:
        raise ValueError("Unknown release")
    # Intro dispatcher hook. Check Start and select the normal final state.
    intro = bytes.fromhex("""
        f0b5 0027 0848 0022 0849 0988 0823 1942
        06d0 0188 0029 03d0 0c21 0180 0449 0a80
        044b 1847 c046 c046
    """) + words(0x03000BE0, 0x030011EC, 0x03001692, 0x08087711)
    # Gameplay entry hook. OR Charge/Wide flags without clearing later upgrades.
    beams = bytes.fromhex("""
        10b5 0648 817a 0322 1143 8172 044b 9e46
        044b 1847 0024 044b 1847 c046
    """) + words(0x03001310, 0x0879ED55, 0x0800DF59, 0x0800DD2D)
    intro_records = [
        (0x87708, bytes.fromhex("00480047") + words(0x0879ED01)),
        (0x79ED00, intro),
    ]
    if version >= 11:
        # Retain Start-to-skip without changing story progression or stats.
        from coop_build import assemble, validate_v5_layout
        records = intro_records + assemble(version, rom=rom, desktop=desktop)
        validate_v5_layout(records, BASE_SIZE, vanilla_stats=True)
        return records
    records += intro_records + [
        (0xDD24, bytes.fromhex("004b1847") + words(0x0879ED41)),
        (0x79ED40, beams),
    ]

    if version >= 3:
        # Charge only. Preserve normal Wide Beam unlock.
        records[1] = (0x28D2B6, bytes([1]))
        index = next(i for i, (a, _) in enumerate(records) if a == 0x79ED40)
        address, data = records[index]
        data = data.replace(bytes.fromhex("0322"), bytes.fromhex("0122"), 1)
        records[index] = address, data
        if version == 3:
            from link_build import assemble
            records += assemble()
        else:
            # Use native handler call hook rather than v2 beam entry hook.
            records = [(a, d) for a, d in records if a not in (0xDD24,0x79ED40)]
            from coop_build import (
                assemble, validate_v4_layout, validate_v5_layout,
            )
            records += assemble(version)
            if version == 4:
                validate_v4_layout(records, BASE_SIZE)
            else:
                validate_v5_layout(records, BASE_SIZE)
    return records

def make_ips(records):
    result = bytearray(b"PATCH")
    for offset, data in records:
        result += offset.to_bytes(3, "big") + len(data).to_bytes(2, "big") + data
    return bytes(result + b"EOF")

def verify_base(base):
    if len(base) != BASE_SIZE or hashlib.sha1(base).hexdigest() != BASE_SHA1:
        raise ValueError("Input ROM must match the supported clean US revision (see README).")

def apply_records(base, records):
    verify_base(base)
    from coop_build import V5_EXT_OFFSET
    for offset, data in records:
        if offset == V5_EXT_OFFSET and base[offset:offset+len(data)] != b"\xff" * len(data):
            raise ValueError("V5 extension range is not erased in the clean ROM.")
    result = bytearray(base)
    for offset, data in records:
        result[offset:offset+len(data)] = data
    return bytes(result)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rom", type=Path, help="Clean local US ROM")
    parser.add_argument("--version", choices=VERSIONS, type=int, default=DEFAULT_VERSION,
                        help="Release to build (default %(default)s)")
    parser.add_argument("--out", type=Path, default=Path("dist"))
    args = parser.parse_args()
    try:
        base = args.rom.read_bytes()
        verify_base(base)
        records = patch_records(args.version, base)
        patched = apply_records(base, records)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    name = "Fusion-Overdrive" + (f"-v{args.version}" if args.version > 1 else "")
    gba = args.out / (name + ".gba")
    ips = args.out / (name + ".ips")
    if gba.resolve() == args.rom.resolve():
        parser.error("Output would overwrite the input ROM")
    args.out.mkdir(parents=True, exist_ok=True)
    gba.write_bytes(patched)
    ips.write_bytes(make_ips(records))
    print(gba, hashlib.sha256(patched).hexdigest())
    print(ips, hashlib.sha256(ips.read_bytes()).hexdigest())

if __name__ == "__main__":
    main()
