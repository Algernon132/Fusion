"""Summarize private frame-sampled v4 linked-core measurements."""

import argparse
import json
from pathlib import Path


def read_samples(path):
    samples = []
    with path.open(encoding="utf-8") as source:
        for line in source:
            row = json.loads(line)
            if not isinstance(row, dict) or set(row) != {
                    "frame", "completed", "local", "remote", "tx_pose", "tx_y", "timer"}:
                raise ValueError("invalid metrics record")
            if (type(row["frame"]) is not int or type(row["completed"]) is not int
                    or row["completed"] < 0):
                raise ValueError("invalid frame or transfer count")
            for key, limit in (("local", 4096), ("remote", 4096),
                               ("tx_pose", 64), ("tx_y", 2048), ("timer", 121)):
                if (not isinstance(row[key], list) or len(row[key]) != 2
                        or any(type(value) is not int or not 0 <= value < limit
                               for value in row[key])):
                    raise ValueError(f"invalid {key} values")
            if samples and row["frame"] != samples[-1]["frame"] + 1:
                raise ValueError("frames must be contiguous and increasing")
            samples.append(row)
    if [row["frame"] for row in samples] != list(range(360, 480)):
        raise ValueError("expected exactly frames 360 through 479")
    return samples


def summarize(samples, start, end, sender):
    window = [row for row in samples if start <= row["frame"] < end]
    if (sender not in (0, 1) or end <= start
            or [row["frame"] for row in window] != list(range(start, end))):
        raise ValueError("incomplete window or invalid sender")
    receiver = 1 - sender
    seen = {}
    ambiguous = set()
    previous_source = None
    source_changes = 0
    for row in window:
        source = row["local"][sender]
        if source != previous_source:
            if previous_source is not None:
                source_changes += 1
            if source in seen:
                ambiguous.add(source)
            else:
                seen[source] = row["frame"]
            previous_source = source

    previous_remote = None
    delays = []
    unmatched = 0
    for row in window:
        frame = row["frame"]
        remote = row["remote"][receiver]
        if previous_remote is not None and remote != previous_remote:
            if remote in seen and remote not in ambiguous and seen[remote] <= frame:
                delays.append(frame - seen[remote])
            else:
                unmatched += 1
        previous_remote = remote
    count = sum(row["completed"] for row in window)
    timers = [row["timer"][receiver] for row in window]
    return {
        "frames": len(window),
        "completed_exchanges": count,
        "exchanges_per_frame": count / len(window),
        "sampled_source_changes": source_changes,
        "sampled_source_tx_pose_rejected": sum(
            row["tx_pose"][sender] > 47 or row["tx_pose"][sender] == 23
            or 32 <= row["tx_pose"][sender] < 38 for row in window),
        "sampled_source_tx_y_rejected": sum(
            row["tx_y"][sender] >= 0x600 for row in window),
        "sampled_receiver_timer_range": [min(timers), max(timers)],
        "matched_remote_changes": len(delays),
        "unmatched_remote_changes": unmatched,
        "sampled_delay_frames": {
            "min": min(delays) if delays else None,
            "max": max(delays) if delays else None,
            "mean": sum(delays) / len(delays) if delays else None,
        },
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path, help="private metrics file from the linked runner")
    args = parser.parse_args()
    samples = read_samples(args.trace)
    print(json.dumps({
        "host_movement": summarize(samples, 360, 420, 0),
        "guest_movement": summarize(samples, 420, 480, 1),
    }, indent=2))


if __name__ == "__main__":
    main()
