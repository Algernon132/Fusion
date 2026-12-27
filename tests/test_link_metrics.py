import json
import tempfile
import unittest
from pathlib import Path

from link_metrics import inspect_wire, read_samples, summarize


def row(frame, source, remote, completed=2):
    return {"frame": frame, "completed": completed,
            "local": [source, 100], "remote": [100, remote],
            "tx_pose": [1, 1], "tx_y": [100, 100], "timer": [120, 120],
            "wire": [[0xffff, 0xffff]] * completed}


class LinkMetricsTests(unittest.TestCase):
    def test_matched_and_skipped_updates(self):
        samples = [row(0, 10, 10), row(1, 11, 10), row(2, 12, 11),
                   row(3, 13, 99), row(4, 14, 13)]
        result = summarize(samples, 0, 5, 0)
        self.assertEqual(result["completed_exchanges"], 10)
        self.assertEqual(result["exchanges_per_frame"], 2)
        self.assertEqual(result["sampled_source_changes"], 4)
        self.assertEqual(result["matched_remote_changes"], 2)
        self.assertEqual(result["unmatched_remote_changes"], 1)
        self.assertEqual(result["sampled_delay_frames"], {"min": 1, "max": 1, "mean": 1})

    def test_revisited_source_is_ambiguous(self):
        samples = [row(0, 10, 10), row(1, 11, 10), row(2, 10, 11),
                   row(3, 12, 10)]
        result = summarize(samples, 0, 4, 0)
        self.assertEqual(result["matched_remote_changes"], 1)
        self.assertEqual(result["unmatched_remote_changes"], 1)

    def test_future_revisit_invalidates_earlier_match(self):
        samples = [row(0, 10, 10), row(1, 11, 10), row(2, 12, 11),
                   row(3, 11, 11)]
        result = summarize(samples, 0, 4, 0)
        self.assertEqual(result["matched_remote_changes"], 0)
        self.assertEqual(result["unmatched_remote_changes"], 1)

    def test_guest_direction_and_filtered_pose_counts(self):
        samples = [row(0, 10, 10), row(1, 10, 10), row(2, 10, 10)]
        for sample, local, remote in zip(samples, [100, 101, 102], [100, 100, 101]):
            sample["local"][1] = local
            sample["remote"][0] = remote
        samples[1]["tx_pose"][1] = 23
        samples[2]["tx_y"][1] = 0x600
        samples[2]["timer"][0] = 110
        result = summarize(samples, 0, 3, 1)
        self.assertEqual(result["matched_remote_changes"], 1)
        self.assertEqual(result["sampled_source_tx_pose_rejected"], 1)
        self.assertEqual(result["sampled_source_tx_y_rejected"], 1)
        self.assertEqual(result["sampled_receiver_timer_range"], [110, 120])

    def test_trace_requires_exact_contiguous_frames_and_valid_values(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "trace.jsonl"
            samples = [row(frame, 10, 10) for frame in range(360, 480)]
            path.write_text("".join(json.dumps(item) + "\n" for item in samples))
            self.assertEqual(read_samples(path), samples)
            samples[2]["frame"] = 363
            path.write_text("".join(json.dumps(item) + "\n" for item in samples))
            with self.assertRaises(ValueError):
                read_samples(path)
            samples[2]["frame"] = 362
            samples[2]["completed"] = True
            path.write_text("".join(json.dumps(item) + "\n" for item in samples))
            with self.assertRaises(ValueError):
                read_samples(path)
            samples[2]["completed"] = 2
            samples[2]["wire"] = [[0, 0]]
            path.write_text("".join(json.dumps(item) + "\n" for item in samples))
            with self.assertRaises(ValueError):
                read_samples(path)

    def test_incomplete_window_rejected(self):
        with self.assertRaises(ValueError):
            summarize([row(0, 10, 10)], 0, 2, 0)

    def test_coordinate_quantum_matches_quantized_positions(self):
        samples = [row(0, 8, 8), row(1, 15, 8), row(2, 16, 8),
                   row(3, 24, 16), row(4, 32, 24)]
        result = summarize(samples, 0, 5, 0, coordinate_quantum=8)
        self.assertEqual(result["coordinate_quantum"], 8)
        self.assertEqual(result["sampled_source_changes"], 3)
        self.assertEqual(result["matched_remote_changes"], 2)

    def test_wire_counts_tags_and_repeats_without_decoding_packets(self):
        sample = row(0, 10, 10, completed=7)
        sample["wire"] = [[0, value] for value in
                          [0xffff, 0x123, 0x456, 0x4000, 0x8000, 0xffff, 0x8001]]
        counts = inspect_wire([sample], 1)
        self.assertEqual(counts, {"tags": [2, 1, 2, 0], "no_data": 2,
                                  "consecutive_same_tag": 1})


if __name__ == "__main__":
    unittest.main()
