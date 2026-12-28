"""Validate the generated v15 campaign graph and its native transition data."""
import unittest
from collections import defaultdict, deque

from campaign_route import EDGES, ROOMS, assembly, native_room_table


class CampaignRouteTests(unittest.TestCase):
    def setUp(self):
        self.edges = defaultdict(list)
        for record in EDGES:
            self.edges[record.source].append(record)

    def find_path(self, source, destination):
        queue = deque([(source, [])])
        seen = {source}
        while queue:
            room, path = queue.popleft()
            if room == destination:
                return path
            for record in self.edges[room]:
                if record.destination in seen:
                    continue
                seen.add(record.destination)
                queue.append((record.destination, path + [record.destination]))
        return []

    def test_native_room_map_and_exact_records_are_valid(self):
        table = native_room_table()
        for room in ROOMS:
            if room.native != 38:
                self.assertEqual(table[room.native], room.route)
        assembly()
        for record in EDGES:
            fields = (
                record.source, record.destination, record.key, record.flags,
                record.x_start, record.x_end, record.y_start, record.y_end,
                record.door_x, record.door_y, record.min_event, record.max_event,
            )
            self.assertTrue(all(0 <= value <= 255 for value in fields))
            self.assertLessEqual(record.x_start, record.x_end)
            self.assertLessEqual(record.y_start, record.y_end)

    def test_graph_reaches_data_room_and_legitimate_arachnus(self):
        to_data = self.find_path(1, 29)
        self.assertGreater(len(to_data), 8)
        self.assertIn(28, to_data)
        to_boss = self.find_path(29, 24)
        self.assertEqual(to_boss[-1], 24)
        self.assertTrue(self.find_path(21, 31))
        self.assertTrue(self.find_path(31, 21))

    def test_non_practice_campaign_has_backtracking(self):
        allowed_one_way = {(30, 8)}
        pairs = {(record.source, record.destination) for record in EDGES}
        missing = {
            (source, destination)
            for source, destination in pairs
            if source != 9 and (destination, source) not in pairs
        } - allowed_one_way
        self.assertEqual(missing, set())

    def test_progression_gates(self):
        by_pair = {
            (record.source, record.destination, record.flags): record
            for record in EDGES
        }
        self.assertEqual(by_pair[(5, 14, 0)].min_event, 3)
        self.assertEqual(by_pair[(23, 24, 0)].min_event, 9)
        self.assertEqual(by_pair[(29, 30, 0)].min_event, 7)


if __name__ == "__main__":
    unittest.main()
