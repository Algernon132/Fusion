"""Index clean US campaign doors by (area, native door index).

This is geometry, not a promise of reachability. Runtime policy still decides
which hatches, story redirects, stations and spawn placements are supported.
"""
from dataclasses import dataclass, asdict
import struct

POINTERS = 0x79B894
AREA_COUNT = 7  # Main Deck and Sectors 1-6
CROSS_AREA = 0x51


@dataclass(frozen=True, order=True)
class DoorID:
    area: int
    index: int


@dataclass(frozen=True)
class Connection:
    source: DoorID
    room: int
    destination: DoorID
    destination_room: int
    bounds: tuple
    kind: int


def read_areas(rom):
    # Sector 5 precedes Sector 4 in ROM order. The first auxiliary area's
    # pointer bounds the last campaign table. Do not assume sorted pointers.
    pointers = [p - 0x08000000 for p in struct.unpack_from('<8I', rom, POINTERS)]
    if len(set(pointers)) != len(pointers) or not 0 <= min(pointers) < max(pointers) < len(rom):
        raise ValueError("Invalid campaign door pointers")
    areas = []
    for start in pointers[:AREA_COUNT]:
        end = min((p for p in pointers if p > start), default=start)
        if end <= start or (end - start) % 12:
            raise ValueError("Invalid campaign door bounds")
        rows = []
        for offset in range(start, end, 12):
            row = rom[offset:offset+12]
            if not row[0]:
                break
            if row[2] > row[3] or row[4] > row[5] or len(rows) >= 256:
                raise ValueError("Invalid campaign door geometry")
            rows.append(row)
        else:
            raise ValueError("Missing campaign door terminator")
        areas.append(rows)
    return areas


def index_doors(areas):
    links = {}
    for area, rows in enumerate(areas):
        for index, row in enumerate(rows):
            source = DoorID(area, index)
            target = row[6]
            other = area
            if row[0] == CROSS_AREA:
                # An elevator can point to index zero. Its reciprocal door
                # identifies the destination area even when indices repeat.
                candidates = [a for a, doors in enumerate(areas)
                              if a != area and target < len(doors)
                              and doors[target][0] == CROSS_AREA and doors[target][6] == index]
                if len(candidates) != 1:
                    raise ValueError(f"Ambiguous or missing area link at {source}")
                other = candidates[0]
            elif source == DoorID(0, 0) and target == 0:
                continue  # Ship start marker
            elif not target or target >= len(rows):
                raise ValueError(f"Invalid local target at {source}")
            links[source] = Connection(source, row[1], DoorID(other, target),
                                       areas[other][target][1], tuple(row[2:6]), row[0])
    return links


if __name__ == '__main__':
    import argparse
    from pathlib import Path
    import json
    from build import verify_base
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rom", type=Path)
    parser.add_argument("--json", action="store_true", help="emit local door metadata")
    args = parser.parse_args()
    rom = args.rom.read_bytes()
    verify_base(rom)
    links = index_doors(read_areas(rom))
    if args.json:
        print(json.dumps([asdict(v) for v in links.values()], indent=2))
    else:
        for area in range(AREA_COUNT):
            exits = [v for v in links.values() if v.source.area == area]
            print(f"Area {area}  {len({v.room for v in exits})} rooms with exits  "
                  f"{len(exits)} doors  {sum(v.destination.area != area for v in exits)} cross-area")
