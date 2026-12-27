"""Route and session regression report for the private v11 linked runner."""
import argparse
from collections import deque, namedtuple
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import time

SHA = "9940f092161e8a6901e6cb8872aa0549ca5a767a62873fcace6d76d72ebf4695"
ROUTE = (3, 6, 7, 6, 3, 0)
FAULTS = ("idle", "shot", "far", "request", "fade")
# Field order must match routeStep in stress_v11.h.
Peer = namedtuple("Peer", """
    room phase state role timer valid same pending grace draw x y rx ry effects oam gear sio
""")


def paired(pair):
    return pair[0].room == pair[1].room and all(
        p.phase == 2 and p.state == 4 and p.timer and p.valid and p.same and not p.grace
        for p in pair)


def cleared(p):
    return p.state == 1 and not any((p.timer, p.valid, p.same, p.pending,
                                     p.draw, p.rx, p.ry, p.effects))


class RouteMonitor:
    def __init__(self):
        self.frame = 469
        self.cuts = []
        self.rooms = []
        self.failed = {}
        self.saves = False
        self.history = [deque(maxlen=16), deque(maxlen=16)]
        self.stale = [0, 0]
        self.peak_oam = 0
        self.current = None
        self.last = None
        self.wait = 0

    def check(self, ok, reason):
        if not ok and reason not in self.failed:
            self.failed[reason] = self.frame

    def cut(self, name, fields):
        start, room, separation, shots, pending, grace = fields
        self.check(start == self.frame+1 and self.current is None, "overlapping_cut")
        self.check(room == (3 if name == "fade" else 0), "unexpected_source_room")
        self.check(name == FAULTS[len(self.cuts) % len(FAULTS)], "scenario_order")
        if name == "shot":
            self.check(shots, "no_live_beam")
        if name == "far":
            self.check(separation >= 1000, "too_close")
        if name == "request":
            self.check(pending == 2 and not grace, "no_pending_door")
        if name == "fade":
            self.check(grace == 24, "no_fade")
        self.current = dict(scenario=name, frame=start, room=room, separation=separation)
        self.cuts.append(self.current)

    def observe(self, frame, lap, age, count, pair):
        self.check(frame == self.frame+1, "frame_gap")
        self.frame = frame
        if age < 0 and all(p.phase == 2 and not p.grace and not p.pending for p in pair):
            self.check(all(p.state == 4 for p in pair), "unexpected_session_reset")
        self.last = pair
        self.check(count == (1 if 0 <= age < 150 else 2), "peripheral_count")
        live = paired(pair)
        self.wait = 0 if live else self.wait+1
        self.check(self.wait < 540, "session_stalled")
        cut = self.current
        if age < 0 and cut is not None:
            self.check("rejoined" in cut and frame-cut["frame"]-cut["rejoined"] >= 30,
                       "unstable_rejoin")
            self.current = cut = None
        if age >= 0:
            if cut is None or age != frame-cut["frame"]:
                raise ValueError("unexpected fault age")
            if cut["scenario"] == "far":
                if age == 0:
                    cut["guest_before"] = pair[1].x
                if age == 149:
                    cut["guest_after"] = pair[1].x
                    self.check(cut.get("guest_before") != pair[1].x, "no_offline_motion")
            if age < 150 and all(map(cleared, pair)):
                cut.setdefault("timeout", age)
            if 90 <= age < 150:
                self.check(all(map(cleared, pair)), "stale_on_timeout")
            if age == 150:
                self.check("timeout" in cut, "missing_timeout")
            if 0 <= age < 150 and "timeout" in cut:
                self.check(all(map(cleared, pair)), "reactivated_offline")
            if age >= 150:
                if live:
                    cut.setdefault("rejoined", age)
                    cut.setdefault("recovery_steps", age-150)
                self.check("rejoined" not in cut or live, "session_flap")
                self.check("timeout" in cut and not any(p.effects for p in pair),
                           "replayed_shot")
            if age == 160:
                cut["siocnt"] = [hex(p.sio) for p in pair]
        for i, p in enumerate(pair):
            self.history[i].append((p.room, p.x & ~7, p.y & ~15))
        for i, p in enumerate(pair):
            self.peak_oam = max(self.peak_oam, p.oam)
            self.check(p.gear, "equipment_changed")
            self.check(p.room in ROUTE, "unknown_room")
            self.check(p.role == 1+16*i, "role_changed")
            self.check(p.oam <= 128, "oam_overflow")
            self.check(not p.draw or (p.same and p.valid and p.room == pair[1-i].room),
                       "unsafe_draw")
            fresh = (p.room, p.rx, p.ry) in self.history[1-i]
            self.stale[i] = self.stale[i]+1 if live and not fresh else 0
            self.check(self.stale[i] < 12, "stale_pose")
            if cut and "rejoined" in cut and age-cut["rejoined"] >= 24:
                self.check((p.rx, p.ry) == (pair[1-i].x & ~7, pair[1-i].y & ~15),
                           "rejoin_position")
        # At the ship there are extra movement steps before the next lap.
        self.check(lap*len(ROUTE) <= len(self.rooms) <= (lap+1)*len(ROUTE), "lap_index")

    def consume(self, line):
        tag, *data = line.strip().split(",")
        if tag == "R":
            fields = list(map(int, data))
            split = 4 + len(Peer._fields)
            self.observe(*fields[:4], (Peer(*fields[4:split]), Peer(*fields[split:])))
        elif tag == "CUT":
            self.cut(data[0], list(map(int, data[1:])))
        elif tag == "MODE":
            if self.current is None:
                raise ValueError("mode outside interruption")
            host, guest, view, refreshed = map(int, data)
            self.current.update(modes=[host, guest], host_view=view, refreshed=bool(refreshed))
        elif tag == "ROOM":
            room, frame = map(int, data)
            self.check(self.last and paired(self.last) and self.last[0].room == room
                       and frame == self.frame+1, "room_disagreement")
            self.rooms.append(room)
        elif tag == "SAVES_OK":
            self.saves = True
        elif tag.startswith("FAIL at frame"):
            self.failed["harness"] = line.strip()[:160]

    def report(self, laps, code):
        self.check(not code, "runner")
        self.check(self.current is None, "unfinished_cut")
        self.check(self.saves, "saves_unverified")
        self.check(self.rooms == list(ROUTE)*laps, "incomplete_route")
        self.check(len(self.cuts) == laps*len(FAULTS), "missing_scenarios")
        self.check(all("rejoined" in c and "modes" in c for c in self.cuts), "recovery_failed")
        return dict(steps=self.frame-469, rooms=self.rooms, interruptions=self.cuts,
                    saves_equal=True if self.saves else None, max_oam=self.peak_oam, exit_code=code,
                    failures=self.failed, passed=not self.failed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runner")
    parser.add_argument("rom", type=Path)
    parser.add_argument("--laps", type=int, default=5)
    parser.add_argument("--offset", type=int, default=42)
    parser.add_argument("--raw-detach", action="store_true")
    args = parser.parse_args()
    if not (1 <= args.laps <= 40 and 0 <= args.offset < 300):
        parser.error("expected 1..40 laps and guest offset 0..299")
    if hashlib.sha256(args.rom.read_bytes()).hexdigest() != SHA:
        parser.error("expected the original v11 build")
    command = [args.runner, args.rom, str(args.offset), "-1", str(args.laps),
               "0", str(int(args.raw_detach))]
    monitor = RouteMonitor()
    start = time.monotonic()
    with tempfile.TemporaryFile(mode="w+", encoding="utf-8") as trace:
        try:
            code = subprocess.run(command, stdout=subprocess.DEVNULL, stderr=trace,
                                  timeout=120+args.laps*90).returncode
        except subprocess.TimeoutExpired:
            code = 124
        elapsed = time.monotonic()-start
        trace.seek(0)
        try:
            for line in trace:
                monitor.consume(line)
        except (TypeError, ValueError, IndexError):
            monitor.check(False, "invalid_trace")
    report = monitor.report(args.laps, code)
    report.update(version=11, sha256=SHA, mgba="0.11.0", offset=args.offset,
                  laps=args.laps, raw_detach=args.raw_detach, wall_seconds=round(elapsed, 3))
    print(json.dumps(report, indent=2, sort_keys=True))
    raise SystemExit(0 if report["passed"] else 1)


if __name__ == "__main__":
    main()
