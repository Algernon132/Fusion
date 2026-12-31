import os
from pathlib import Path
import unittest

from campaign_catalog import DoorID, index_doors, read_areas
from campaign_route import campaign_edges, native_room_table, sector_edges, SECTOR_ROUTES


def row(room, target, kind=20):
    return bytes([kind, room, 2, 2, 5, 8, target]) + bytes(5)


class CatalogTests(unittest.TestCase):
    def test_zero_is_a_valid_sector_door(self):
        areas = [[row(0, 0), row(28, 0, 81)], [row(41, 1, 81)]]
        graph = index_doors(areas)
        self.assertEqual(graph[DoorID(0, 1)].destination, DoorID(1, 0))
        self.assertEqual(graph[DoorID(1, 0)].destination_room, 28)
        self.assertNotIn(DoorID(0, 0), graph)
        for invalid in (areas[:1], areas + [areas[1]], [[row(0, 2)]]):
            with self.assertRaises(ValueError):
                index_doors(invalid)

    def test_event_redirect_preserves_source_geometry(self):
        edges = list(campaign_edges([row(32, 1), row(13, 0)], desktop=True))
        for shortcut in (True, False):
            pair = [r for r in edges if bool(r.flags) == shortcut]
            self.assertEqual([(r.destination, r.min_event, r.max_event) for r in pair],
                             [(21, 0, 8), (74, 9, 255)])
            self.assertEqual({(r.door_x, r.door_y) for r in pair}, {(2, 8)})
        self.assertEqual(native_room_table(desktop=True)[74], 74)
        self.assertEqual(native_room_table()[74], 0)

    @unittest.skipUnless(os.getenv('FUSION_ROM'), 'optional clean US ROM')
    def test_campaign_geometry(self):
        rom = Path(os.environ['FUSION_ROM']).read_bytes()
        areas = read_areas(rom)
        graph = index_doors(areas)
        self.assertEqual(len(graph), 890)
        self.assertEqual(len({(e.source.area, e.room) for e in graph.values()}), 381)
        cross = [e for e in graph.values() if e.source.area != e.destination.area]
        self.assertEqual(len(cross), 34)
        for edge in cross:
            self.assertEqual(graph[edge.destination].destination, edge.source)
        self.assertEqual(graph[DoorID(0, 66)].destination_room, 39)

        shortcuts = {(e.source, e.destination): e.min_event for e in sector_edges(graph) if e.flags}
        self.assertEqual(shortcuts[33, 80], 13)
        self.assertEqual(shortcuts[80, 33], 13)
        self.assertEqual(shortcuts[81, 82], 14)
        east = [SECTOR_ROUTES[1, room] for room in (0, 3, 4, 5, 6, 32)]
        for src, dst in zip(east, east[1:]):
            self.assertEqual(shortcuts[src, dst], 14)
            self.assertEqual(shortcuts[dst, src], 14)
        self.assertNotEqual(SECTOR_ROUTES[1, 0], native_room_table(desktop=True)[0])
        broken = dict(graph)
        broken[DoorID(0, 67)] = graph[DoorID(0, 66)]
        with self.assertRaises(ValueError):
            list(sector_edges(broken))
