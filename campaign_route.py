"""Generate the v15 campaign room graph without embedding game data."""
from dataclasses import dataclass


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


EDGES = (
    edge(1, 2, LEFT, 2, 7, y_end=10),
    edge(2, 1, RIGHT, 31, 7, y_end=10),
    edge(2, 3, LEFT, 2, 5, y_end=8),
    edge(3, 2, RIGHT, 16, 35, y_end=38),
    edge(3, 4, LEFT, 2, 5, y_end=8),
    edge(4, 3, RIGHT, 31, 5, y_end=8),
    edge(4, 5, LEFT, 2, 5, y_end=8),
    edge(5, 4, RIGHT, 16, 35, y_end=38),
    edge(5, 6, LEFT, 2, 35, y_end=38),
    edge(5, 7, LEFT, 2, 15),
    edge(5, 11, LEFT, 2, 5, y_end=8, min_event=3),
    edge(5, 14, RIGHT, 16, 16, y_end=19, min_event=3),
    edge(6, 5, RIGHT, 16, 5, y_end=8),
    edge(6, 7, LEFT, 2, 5, y_end=8),
    edge(7, 5, RIGHT, 31, 5),
    edge(7, 6, RIGHT, 16, 25, y_end=28),
    edge(7, 8, LEFT, 2, 5, y_end=8),
    edge(8, 7, RIGHT, 31, 5, y_end=8),
    edge(8, 9, RIGHT, 17, 16, y_end=19),
    edge(8, 26, LEFT, 2, 5, y_end=8),
    edge(9, 8, RIGHT, 31, 6, y_end=9),
    edge(9, 10, UP, 0, 0, shortcut=True, min_event=2),
    edge(11, 5, RIGHT, 16, 15, y_end=18),
    edge(11, 12, UP, 8, 2, shortcut=True),
    edge(12, 11, DOWN, 8, 21, shortcut=True),
    edge(12, 13, RIGHT, 16, 5, y_end=8),
    edge(13, 12, LEFT, 2, 5, y_end=8),
    edge(14, 5, LEFT, 2, 6, y_end=9),
    edge(14, 15, RIGHT, 16, 5, y_end=8),
    edge(15, 14, LEFT, 2, 5, y_end=8),
    edge(15, 16, RIGHT, 16, 5, y_end=8),
    edge(16, 15, LEFT, 2, 25, y_end=28),
    edge(16, 17, RIGHT, 16, 5, y_end=8),
    edge(16, 25, RIGHT, 31, 24, y_end=26),
    edge(17, 16, LEFT, 2, 5, y_end=8),
    edge(17, 18, RIGHT, 16, 5, y_end=8),
    edge(18, 17, LEFT, 2, 15, y_end=18),
    edge(18, 19, UP, 16, 5, y_end=8, shortcut=True),
    edge(19, 18, DOWN, 2, 15, y_end=18),
    edge(19, 20, UP, 8, 2, shortcut=True),
    edge(20, 19, DOWN, 8, 21, shortcut=True),
    edge(20, 21, LEFT, 2, 5, y_end=8),
    edge(21, 20, RIGHT, 31, 25, y_end=28),
    edge(21, 22, RIGHT, 46, 15, y_end=17),
    edge(21, 31, LEFT, 2, 15, y_end=18),
    edge(22, 21, LEFT, 2, 5, y_end=7),
    edge(22, 23, DOWN, 16, 68, y_end=70),
    edge(23, 22, LEFT, 2, 18, y_end=20),
    edge(23, 24, RIGHT, 31, 15, y_end=18, min_event=9),
    edge(24, 23, RIGHT, 32, 15, y_end=18),
    edge(24, 25, LEFT, 2, 24, y_end=26),
    edge(25, 16, LEFT, 2, 4, y_end=6),
    edge(25, 24, RIGHT, 46, 4, y_end=6),
    edge(26, 8, RIGHT, 31, 5, y_end=8),
    edge(26, 27, LEFT, 2, 5, y_end=8),
    edge(27, 26, RIGHT, 16, 5, y_end=8),
    edge(27, 28, DOWN, 8, 17, shortcut=True),
    edge(28, 27, UP, 8, 2, shortcut=True),
    edge(28, 29, UP, 8, 2, shortcut=True),
    edge(29, 28, DOWN, 8, 21, shortcut=True),
    edge(29, 30, RIGHT, 16, 5, y_end=8, min_event=7),
    edge(30, 8, RIGHT, 31, 5, y_end=8),
    edge(30, 29, LEFT, 2, 5, y_end=8),
    edge(31, 21, RIGHT, 16, 5, y_end=8),
    edge(1, 2, LEFT, 0, 0, shortcut=True),
    edge(2, 3, UP, 0, 0, shortcut=True),
    edge(3, 4, UP, 0, 0, shortcut=True),
    edge(3, 2, DOWN, 0, 0, shortcut=True),
    edge(4, 5, LEFT, 0, 0, shortcut=True),
    edge(5, 11, UP, 0, 0, shortcut=True, min_event=3),
    edge(5, 14, RIGHT, 0, 0, shortcut=True, min_event=3),
    edge(7, 8, DOWN, 0, 0, shortcut=True),
    edge(8, 9, DOWN, 0, 0, shortcut=True),
    edge(8, 26, LEFT, 0, 0, shortcut=True),
    edge(14, 15, RIGHT, 0, 0, shortcut=True),
    edge(16, 17, RIGHT, 0, 0, shortcut=True),
    edge(17, 18, RIGHT, 0, 0, shortcut=True),
    edge(19, 20, UP, 0, 0, shortcut=True),
    edge(20, 21, LEFT, 0, 0, shortcut=True),
    edge(21, 22, RIGHT, 0, 0, shortcut=True),
    edge(21, 31, LEFT, 0, 0, shortcut=True),
    edge(22, 23, DOWN, 0, 0, shortcut=True),
    edge(23, 24, RIGHT, 0, 0, shortcut=True, min_event=9),
    edge(26, 27, LEFT, 0, 0, shortcut=True),
    edge(27, 28, DOWN, 0, 0, shortcut=True),
    edge(29, 30, RIGHT, 0, 0, shortcut=True, min_event=7),
    edge(30, 8, RIGHT, 0, 0, shortcut=True),
)


def native_room_table():
    table = [0] * (max(room.native for room in ROOMS) + 1)
    for room in ROOMS:
        if table[room.native] and table[room.native] not in (10, 24):
            raise ValueError(f"Duplicate native room mapping for {room.native}")
        if room.native != 38:
            table[room.native] = room.route
    return table


def validate():
    routes = {room.route for room in ROOMS}
    for record in sorted(EDGES, key=lambda record: (record.source, record.flags)):
        if record.source not in routes or record.destination not in routes:
            raise ValueError(f"Unknown route edge {record}")
        if record.key not in (LEFT, RIGHT, UP, DOWN):
            raise ValueError(f"Invalid edge key {record.key}")
        if record.min_event > record.max_event:
            raise ValueError(f"Invalid event range {record}")
        for name in ("x_start", "x_end", "y_start", "y_end",
                     "door_x", "door_y", "min_event", "max_event"):
            if not 0 <= getattr(record, name) <= 255:
                raise ValueError(f"Edge {name} is out of range: {record}")
        if record.x_start > record.x_end or record.y_start > record.y_end:
            raise ValueError(f"Invalid coordinate range {record}")


def assembly():
    validate()
    room_table = native_room_table()
    records = (
        "\n.align 4\nv15_room_table:\n.byte "
        + ", ".join(str(value) for value in room_table)
        + "\n.align 4\nv15_edge_table:\n"
    )
    for record in sorted(EDGES, key=lambda record: (record.source, record.flags)):
        records += ".byte " + ", ".join(str(getattr(record, field)) for field in (
            "source", "destination", "key", "flags", "x_start", "x_end",
            "y_start", "y_end", "door_x", "door_y", "min_event", "max_event",
        )) + "\n"
    return records + ".byte 0xff, 0xff\n.ltorg\n"

