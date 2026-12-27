"""Reduce private v8 observations to a reproducible, asset-free JSON report."""
import argparse
import collections
import hashlib
import json
import math
from pathlib import Path
import subprocess
import tempfile
import time

ROM_SHA = "2c2a37fcd409dc7a45ac0e5aeb8993077ba78a13ffe145388a87098400ff3155"
# Keep in the same order as observe() in stress_v8.h.
Sample = collections.namedtuple("Sample", """
    keys magic state valid timer role x y rx ry enabled sentinel epoch hp enemy_x
    energy oam ready pixels local remote weapons invalid dirty sp frame
""")
WEAPONS = ("beam", "charge", "missile", "bomb")
GAP = 480


def online(p):
    return p.magic == 0x4f50 and p.state == 4 and p.valid and p.timer


class Monitor:
    def __init__(self, length, detach=False):
        self.detach = detach
        self.cable = {}
        self.length = length
        self.n = 0
        self.history = [collections.deque(maxlen=16) for _ in range(2)]
        self.last = [[-1000]*16 for _ in range(2)]
        self.previous = None
        self.cost = []
        self.runs = collections.Counter()
        self.peaks = collections.Counter()
        self.events = {}
        self.recovery = [{}, {}]
        self.players = [dict(max_oam=0, min_sp=0x03008000, min_energy=199,
                             visible_samples=0, weapon_frames=dict.fromkeys(WEAPONS, 0),
                             jump_inputs=0, moving_frames=0) for _ in range(2)]
        self.rounds = self.knockouts = 0

    def watch(self, name, bad, limit=1):
        self.runs[name] = self.runs[name]+1 if bad else 0
        self.peaks[name] = max(self.runs[name], self.peaks[name])
        if self.runs[name] >= limit and name not in self.events:
            self.events[name] = {
                "first_step": self.n-limit, "threshold": limit,
                "at_detection": [
                    dict(keys=p.keys, state=p.state, timer=p.timer, x=p.x, y=p.y,
                         rx=p.rx, ry=p.ry, epoch=p.epoch, hp=p.hp, oam=p.oam,
                         pixels=p.pixels, effects=p.remote) for p in self.current
                ],
            }

    def step(self, t, gap, leaving, us, pair):
        if t != self.n:
            raise ValueError("missing or out-of-order observation")
        self.n += 1
        self.current = pair
        if t >= self.length:
            return
        self.cost.append(us)
        active = all(map(online, pair))
        expected = next(((t-self.length*k//3, 2-k) for k in (1, 2)
                         if 0 <= t-self.length*k//3 < GAP), (-1, -1))
        if (gap, leaving) != expected:
            raise ValueError("incorrect interruption schedule")
        if gap >= 0:
            recovery = self.recovery[leaving]
            peer = pair[1-leaving]
            if not pair[leaving].magic and not peer.timer and not peer.valid:
                recovery.setdefault("timeout", gap)
                self.watch(f"p{2-leaving}.uncleared", bool(peer.remote or peer.hp or peer.enabled))
            if active and "timeout" in recovery:
                recovery.setdefault("rejoined", gap)
        age = t - self.length//2 if self.detach else -1
        if 0 <= age < 150 and all(not p.timer and not p.valid for p in pair):
            self.cable.setdefault("both_timed_out", age)
            self.watch("cable.uncleared", any(p.enabled or p.remote or p.hp for p in pair))
        if 150 <= age < 330 and active:
            self.cable.setdefault("automatic", age)
        if 330 <= age < 810:
            if not pair[1].magic:
                self.cable.setdefault("guest_exit", age)
            if active and "guest_exit" in self.cable:
                self.cable.setdefault("after_guest_reentry", age)
        normal = (gap < 0 or gap >= 430) and not 0 <= age < 760
        self.watch("unexpected_disconnect", normal and not active)
        a, b = pair
        tracking = active and normal
        if tracking and self.previous:
            old = self.previous[0]
            self.rounds += bool(a.sentinel and (not old.sentinel or old.epoch != a.epoch))
            self.knockouts += bool(a.sentinel and old.hp and not a.hp)
        self.watch("enemy_state", tracking and (a.enabled, a.sentinel, a.epoch, a.hp)
                   != (b.enabled, b.sentinel, b.epoch, b.hp), 60)
        self.watch("enemy_hp", tracking and a.hp != b.hp, 60)
        self.watch("patrol_drift", tracking and a.hp and b.hp and a.sentinel and b.sentinel
                   and abs(a.enemy_x-b.enemy_x) > 48, 60)
        for i, p in enumerate(pair):
            if not tracking:
                self.history[i].clear()
                self.last[i] = [-1000]*16
            self.history[i].append((p.x & ~7, p.y & ~7))
            for slot in range(16):
                if p.local & (1 << slot):
                    self.last[i][slot] = t
        for i, p in enumerate(pair):
            prefix = f"p{i+1}."
            other = 1-i
            stats = self.players[i]
            self.watch(prefix+"skew", abs(p.frame-t-391) > 2)
            self.watch(prefix+"scratch_tail", p.magic == 0x4f50 and p.dirty)
            self.watch(prefix+"oam", p.magic == 0x4f50 and p.oam > 128)
            self.watch(prefix+"invalid_slot", p.magic == 0x4f50 and p.invalid)
            self.watch(prefix+"stack", tracking and not 0x03006800 <= p.sp <= 0x03008000)
            self.watch(prefix+"bounds", tracking and (
                p.hp > 8 or not 1 <= p.energy <= 199 or p.role != 1+16*i
                or p.rx >= 0xc40 or p.ry >= 0x600))
            # Remote coordinates in the render buffer are smoothed separately
            # from the quantized snapshot. Give transient culling time to clear.
            self.watch(prefix+"render_flag", tracking and not p.ready and p.pixels >= 0, 30)
            self.watch(prefix+"position", tracking and
                       (p.rx, p.ry) not in self.history[other], 12)
            visible = tracking and p.pixels >= 0 and abs(p.rx-p.x) > 128
            self.watch(prefix+"missing_suit", visible and (not p.ready or not p.pixels), 30)
            stale = any(p.remote & (1 << s) and t-self.last[other][s] > 96
                        for s in range(16))
            self.watch(prefix+"stale_effect", tracking and stale)
            if tracking:
                stats["visible_samples"] += int(visible)
                stats["min_sp"] = min(stats["min_sp"], p.sp)
                stats["max_oam"] = max(stats["max_oam"], p.oam)
                stats["min_energy"] = min(stats["min_energy"], p.energy)
                stats["jump_inputs"] += int(bool(p.keys & 1))
                if self.previous:
                    stats["moving_frames"] += int(p.x != self.previous[i].x)
                for bit, name in enumerate(WEAPONS):
                    stats["weapon_frames"][name] += int(bool(p.weapons & (1 << bit)))
        self.previous = pair if tracking else None

    def finish(self):
        if self.detach:
            for key in ("both_timed_out", "automatic", "after_guest_reentry"):
                if key not in self.cable:
                    self.events["cable."+key] = {}
        for i, recovery in enumerate(self.recovery):
            if "rejoined" not in recovery:
                self.events[f"p{i+1}.recovery"] = recovery
        for i, stats in enumerate(self.players):
            if not all(stats["weapon_frames"].values()) or not all(
                    stats[k] for k in ("visible_samples", "jump_inputs", "moving_frames")):
                self.events[f"p{i+1}.coverage"] = {}
        if not self.rounds or not self.knockouts:
            self.events["encounter_coverage"] = {}
        costs = sorted(self.cost)
        return dict(cable=self.cable, observations=self.n, players=self.players, recovery=self.recovery,
                    sentinel_rounds=self.rounds, knockouts=self.knockouts,
                    longest_streak=dict(self.peaks), failures=self.events,
                    advance_cpu_us={str(q): costs[math.ceil(len(costs)*q/100)-1]
                                    for q in (50, 95, 99, 100)} if costs else {})


def reduce_trace(stream, length, exit_code, detach=False):
    monitor = Monitor(length, detach)
    saves = False
    failure = None
    for line in stream:
        if line.startswith("S,"):
            fields = list(map(int, line.rstrip().split(",")[1:]))
            w = len(Sample._fields)
            pair = Sample(*fields[4:4+w]), Sample(*fields[4+w:])
            monitor.step(*fields[:4], pair)
        elif line.startswith("MODE,"):
            host, guest, known, refreshed = map(int, line.split(",")[1:])
            monitor.cable.update(host_mode=host, guest_mode=guest, host_view=known,
                                 refreshed=bool(refreshed))
        elif line.startswith("SIO,"):
            monitor.cable["siocnt_before_guest_exit"] = [hex(int(x)) for x in line.split(",")[1:]]
        elif line.strip() == "SAVES_OK":
            saves = True
        elif line.startswith("FAIL at frame"):
            failure = line.strip()[:160]
    result = monitor.finish()
    if exit_code or not saves or monitor.n != length+200:
        result["failures"]["runner"] = dict(exit_code=exit_code, detail=failure)
    return dict(result, saves_equal=saves, passed=not result["failures"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runner")
    parser.add_argument("rom", type=Path)
    parser.add_argument("--seed", type=int, default=8001)
    parser.add_argument("--frames", type=int, default=14400)
    parser.add_argument("--offset", type=int, default=42)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--detach", action="store_true")
    modes.add_argument("--raw-detach", action="store_true")
    args = parser.parse_args()
    args.detach = args.detach or args.raw_detach
    if not (0 < args.seed < 2**32 and 10800 <= args.frames <= 108000 and 0 <= args.offset < 300):
        parser.error("seed 1..4294967295, frames 10800..108000, offset 0..299")
    if hashlib.sha256(args.rom.read_bytes()).hexdigest() != ROM_SHA:
        parser.error("expected the pinned v8 GBA digest")
    command = [args.runner, args.rom, str(args.offset), "-1", str(args.frames),
               str(args.seed), str(2 if args.raw_detach else int(args.detach))]
    start = time.monotonic()
    with tempfile.TemporaryFile(mode="w+", encoding="utf-8") as stream:
        try:
            code = subprocess.run(command, stdout=subprocess.DEVNULL, stderr=stream,
                                  timeout=120+args.frames/20).returncode
        except subprocess.TimeoutExpired:
            code = 124
        elapsed = time.monotonic()-start
        stream.seek(0)
        try:
            result = reduce_trace(stream, args.frames, code, args.detach)
        except (TypeError, ValueError) as error:
            result = dict(passed=False, failures={"trace": str(error)[:120]})
    result.update(raw_detach=args.raw_detach, detach=args.detach, schema=1,
                  mgba="0.11.0", version=8, sha256=ROM_SHA, seed=args.seed,
                  offset=args.offset, frames=args.frames, wall_seconds=round(elapsed, 3))
    print(json.dumps(result, sort_keys=True, indent=2))
    raise SystemExit(0 if result["passed"] else 1)


if __name__ == "__main__":
    main()
