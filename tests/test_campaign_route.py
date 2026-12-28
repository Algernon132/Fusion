"""Exercise the reader using invented door coordinates and optional US input."""
import os
from pathlib import Path
import struct
import unittest

from campaign_route import POINTERS, ROOMS, SHORTCUTS, assembly, connections, read_doors


def fixture():
    native = {r.route: r.native for r in ROOMS}
    rows = [bytes([1]) + bytes(11)]
    for source, dest in SHORTCUTS:
        # Each record points at its partner, including one-way source doors.
        rows.append(bytes([1, native[source], 5, 5, 4, 7, len(rows)+1, 224]) + bytes(4))
        rows.append(bytes([1, native[dest]]) + bytes(10))
    rows.append(bytes(12))
    rom = bytearray(POINTERS+8)
    struct.pack_into("<II", rom, POINTERS, 0x08000000, 0x08000000+12*len(rows))
    rom[:12*len(rows)] = b"".join(rows)
    return rom


class CampaignRouteTests(unittest.TestCase):
    def test_native_coordinates_and_target(self):
        rom = fixture()
        rom[12+5] = 12
        first = next(connections(read_doors(rom)))
        self.assertEqual((first.source, first.destination, first.door_y), (3, 4, 12))
        rom[24+1] = 0
        self.assertEqual(next(connections(read_doors(rom))).destination, 1)

    def test_bad_bounds_and_target(self):
        rom = fixture()
        rom[18] = 255
        with self.assertRaises(ValueError):
            assembly(rom)
        rom[POINTERS:POINTERS+4] = bytes(4)
        with self.assertRaises(ValueError):
            read_doors(rom)

    @unittest.skipUnless(os.getenv("FUSION_ROM"), "optional clean US ROM")
    def test_us_campaign(self):
        from build import verify_base
        rom = Path(os.environ["FUSION_ROM"]).read_bytes()
        verify_base(rom)
        assembly(rom)
        edges = list(connections(read_doors(rom)))
        pairs = {(r.source, r.destination) for r in edges}
        self.assertFalse(set(SHORTCUTS) - pairs)
        for path in ([1,2,3,4,5,6,7,8,9,8,7,6,5,11,12,13,12,11,5],
                     [8,26,27,28,29,30,8], [5,14,15,16,17,18,19,20,21,22,23,24]):
            self.assertFalse(set(zip(path, path[1:])) - pairs)
        self.assertNotIn((28, 27), pairs)
        self.assertEqual([r.destination for r in edges if r.source == 28], [29])
