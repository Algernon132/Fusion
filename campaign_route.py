"""Generate the v15 campaign room graph without embedding game data."""
from dataclasses import dataclass, replace
from campaign_catalog import POINTERS, DoorID, index_doors, read_areas


LEFT = 32
RIGHT = 16
UP = 64
DOWN = 128
SHORTCUT = 1


@dataclass(frozen=True)
class Room:
    route: int
    native: int
    name: str


@dataclass(frozen=True)
class Edge:
    source: int
    destination: int
    key: int
    x_start: int
    x_end: int
    y_start: int
    y_end: int
    door_x: int
    door_y: int
    min_event: int = 0
    max_event: int = 255
    flags: int = 0


ROOMS = (
    Room(1, 0, "Samus' ship"),
    Room(2, 3, "Docking corridor"),
    Room(3, 6, "Main Deck shaft"),
    Room(4, 7, "Upper corridor"),
    Room(5, 18, "Central shaft"),
    Room(6, 16, "Navigation Room 1"),
    Room(7, 20, "West access"),
    Room(8, 23, "Quarantine access"),
    Room(9, 71, "Quarantine Bay"),
    Room(10, 38, "Arachnus practice"),
    Room(11, 75, "Habitation lower lift"),
    Room(12, 76, "Habitation upper lift"),
    Room(13, 11, "Habitation station"),
    Room(14, 70, "Operations approach"),
    Room(15, 33, "Operations passage"),
    Room(16, 21, "Operations junction"),
    Room(17, 9, "Navigation Room 2"),
    Room(18, 12, "Operations elevator access"),
    Room(19, 61, "Operations lower elevator"),
    Room(20, 60, "Operations upper elevator"),
    Room(21, 13, "Operations lobby"),
    Room(22, 35, "Escape shaft"),
    Room(23, 10, "Arachnus antechamber"),
    Room(24, 38, "Arachnus"),
    Room(25, 14, "Post-Arachnus passage"),
    Room(26, 41, "Data approach"),
    Room(27, 19, "Data lift"),
    Room(28, 34, "Data lobby"),
    Room(29, 40, "Missile Data Room"),
    Room(30, 42, "Data return"),
    Room(31, 32, "Navigation Room 3"),
)


def edge(source, destination, key, x, y, *, x_end=None, y_end=None,
         door_x=None, door_y=None, min_event=0, max_event=255, shortcut=False):
    return Edge(
        source, destination, key, x, x_end if x_end is not None else x,
        y, y_end if y_end is not None else y,
        door_x if door_x is not None else x,
        door_y if door_y is not None else y,
        min_event, max_event, SHORTCUT if shortcut else 0,
    )


# Only co-op policy lives here. Each shortcut inherits the actual source
# door of its ordinary transition. Route 10 is a practice-only exception.
SHORTCUTS = {
    (3, 4): UP, (3, 2): DOWN, (5, 11): UP, (5, 14): RIGHT,
    (7, 8): UP, (7, 6): DOWN, (8, 7): UP, (8, 9): DOWN,
    (8, 26): LEFT, (11, 12): UP, (12, 11): DOWN,
    (14, 15): RIGHT, (16, 17): RIGHT, (17, 18): RIGHT,
    (18, 19): UP, (19, 20): UP, (20, 19): DOWN, (20, 21): LEFT,
    (21, 22): RIGHT, (21, 31): LEFT, (22, 23): DOWN,
    (23, 24): RIGHT, (26, 27): LEFT, (27, 28): DOWN,
    (28, 29): UP, (29, 28): DOWN, (29, 30): RIGHT, (30, 8): RIGHT,
}
MIN_EVENT = {(5, 11): 3, (5, 14): 3, (8, 26): 3,
             (23, 24): 9, (25, 24): 9, (29, 30): 7}



# The frozen v15/v16 table labels the shaft at 40 as Missile Data.
# On desktop follow the real Navigation 3 hatch to the terminal in 39.
DESKTOP_ROOMS = tuple(Room(29, 39, room.name) if room.route == 29 else room
                      for room in ROOMS) + (Room(74, 74, "Operations lobby, power outage"),)
DESKTOP_SHORTCUTS = {**SHORTCUTS, (15, 16): RIGHT, (31, 29): LEFT,
                     (29, 31): RIGHT, (31, 21): RIGHT, (21, 20): DOWN, (74, 22): RIGHT,
                     (19, 18): LEFT, (18, 17): LEFT}
DESKTOP_MIN_EVENT = {**MIN_EVENT, (15, 16): 3, (31, 29): 5, (29, 31): 7, (21, 22): 9, (74, 22): 9}


def native_room_table(*, desktop=False):
    rooms = DESKTOP_ROOMS if desktop else ROOMS
    table = [0] * (max(room.native for room in rooms) + 1)
    used = set()
    for room in rooms:
        if room.route == 10:
            continue
        if table[room.native] or room.route in used or not 1 <= room.route <= (254 if desktop else 31):
            raise ValueError("Invalid room mapping")
        table[room.native] = room.route
        used.add(room.route)
    return table


def read_doors(rom):
    """Read the US Main Deck table, bounded by the next area's pointer."""
    import struct
    start, end = struct.unpack_from("<II", rom, POINTERS)
    start -= 0x08000000
    end -= 0x08000000
    if not 0 <= start < end <= len(rom) or (end-start) % 12:
        raise ValueError("Invalid door table bounds")
    doors = []
    for offset in range(start, end, 12):
        row = rom[offset:offset+12]
        if not row[0]:
            return doors
        doors.append(row)
    raise ValueError("Missing door terminator")


def connections(doors, *, desktop=False, catalog=None):
    """Follow destination indices only within the supported room set."""
    table = native_room_table(desktop=desktop)
    rooms = {n: route for n, route in enumerate(table) if route}
    shortcuts = DESKTOP_SHORTCUTS if desktop else SHORTCUTS
    gates = DESKTOP_MIN_EVENT if desktop else MIN_EVENT
    seen = set()
    for index, row in enumerate(doors):
        _, room, x, right, y, bottom, target, facing = row[:8]
        if not target or room not in rooms:
            continue
        if target >= len(doors) or x > right or y > bottom:
            raise ValueError("Invalid native door")
        if catalog is None:
            other = doors[target][1]
        else:
            link = catalog[DoorID(0, index)]
            if link.destination.area != 0:
                continue  # No native sector spawn policy yet.
            other = link.destination_room
        if other not in rooms:
            continue
        pair = rooms[room], rooms[other]
        if desktop and pair == (8, 26):
            continue  # Unsupported west branch ends in a vertical shaft.
        if pair in seen:
            raise ValueError(f"Multiple doors need a selector for {pair}")
        seen.add(pair)
        minimum = gates.get(pair, 0)
        if right == x:
            # Horizontal hatches use the signed entry offset for direction.
            key = LEFT if facing < 128 else RIGHT
            lo, hi = (x, x+1) if key == LEFT else (x-2, x)
            if pair == (13, 12):
                hi = x+2  # closed station hatch
            if pair == (8, 9):
                lo, hi = x-1, x+1
            yield edge(*pair, key, lo, y, x_end=hi, y_end=bottom+1,
                       door_x=x, door_y=bottom, min_event=minimum)
        if pair in shortcuts:
            yield edge(*pair, shortcuts[pair], x, bottom, shortcut=True,
                       min_event=minimum)


# Native event overrides use the same source hatch but load a different room.
# Each destination has its own arrival identity and its own ROM-derived exits.
DESKTOP_REDIRECTS = {(31, 21): (9, 74)}


def campaign_edges(doors, *, desktop=False, catalog=None):
    for record in connections(doors, desktop=desktop, catalog=catalog):
        redirect = DESKTOP_REDIRECTS.get((record.source, record.destination)) if desktop else None
        if not redirect:
            yield record
            continue
        event, target = redirect
        yield replace(record, max_event=event-1)
        yield replace(record, destination=target, min_event=event)


def assembly(rom, *, desktop=False):
    if desktop:
        areas = read_areas(rom)
        records = list(campaign_edges(areas[0], desktop=True, catalog=index_doors(areas)))
    else:
        records = list(campaign_edges(read_doors(rom)))
    # Practice deliberately enters via the antechamber's real boss door.
    boss = next(r for r in records if (r.source, r.destination) == (23, 24))
    records.append(edge(9, 10, UP, boss.door_x, boss.door_y, shortcut=True))
    table = native_room_table(desktop=desktop)
    lines = [".align 4", "v15_room_table:",
             ".byte " + ", ".join(map(str, table)), ".align 4", "v15_edge_table:"]
    keys = {}
    for r in sorted(records, key=lambda r: (r.source, -r.flags)):
        if r.flags:
            ranges = keys.setdefault((r.source, r.key), [])
            if any(lo <= r.max_event and r.min_event <= hi for lo, hi in ranges):
                raise ValueError("Ambiguous shortcut")
            ranges.append((r.min_event, r.max_event))
        fields = (r.source, r.destination, r.key, r.flags, r.x_start, r.x_end,
                  r.y_start, r.y_end, r.door_x, r.door_y, r.min_event, r.max_event)
        if not all(0 <= n <= 255 for n in fields):
            raise ValueError("Door record out of range")
        lines.append(".byte " + ", ".join(map(str, fields)))
    return "\n" + "\n".join(lines + [".byte 255, 255", ".ltorg", ""])
