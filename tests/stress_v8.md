# F14 • Two-player v8 stability tests

Run from the repository root on Linux with Python 3.10+, the pinned Python
requirements, curl, tar, CMake, Make and a C/C++ toolchain. The shell
runner downloads and checksum-checks mGBA 0.11.0, compiles a temporary
headless runner and keeps game data local. Use your own clean US input.
Do not add game files, private traces or captures to Git or CI.

```sh
python -m pip install -r requirements.txt
python -m unittest discover -s tests -v
python build.py /private/clean.gba --version 8
sh tests/run_linked_v6.sh 8 stress > dist/soak.json
sh tests/run_linked_v6.sh 8 stress --seed 8002 --offset 288 --frames 18000 > dist/skew.json
sh tests/run_linked_v6.sh 8 stress --seed 8003 --offset 0 --frames 21600 > dist/aligned.json
# Separate hot-attach probe. Compare with --raw-detach to reproduce #27.
sh tests/run_linked_v6.sh 8 stress --detach > dist/detach.json
```

The existing `sh tests/run_linked_v6.sh 8` remains the short scripted
suite. The added Python unit tests exercise monitor decisions on synthetic
samples without a ROM. Only the shell runs above execute linked cores.

## Reproduction and interpretation

Default seed 8001, guest phase offset 42 runLoop calls, 14,400 frame steps
(about four minutes at game speed). Use seeds 1–4294967295, offsets 0–299
and lengths 10,800–108,000. Use the exact same arguments to replay a
report. Each step advances both runnable cores until both frame counters
pass the requested boundary. Actual frames can differ slightly. The
script checks the menu, both suits and connection at frame 390 before
stress step zero. A further 200 steps exit and compare both disposable
story saves. This exercises the isolated room only.

Every 900 steps P1 requests a sentinel round. A weapon sequence and
independent seeded action choices exercise movement, jumping, rapid fire,
charging, missiles, double Down, rolling and bombs. Idle intervals allow
effects to expire. Input counts describe requests. The test also requires
actual X movement, both peers receiving all four effect kinds, on-screen
samples, a sentinel round and a host KO. It does not assume every button
press takes effect. The guest exits at one third and the host at two
thirds. Each must time out on the other screen, clear effects and enemy
state, and return via normal controls. Live tracking resumes at age 430
of each 480-step window. Recovery arrays are ordered P1 then P2.

The runner requires the v8 digest in stress_v8.py. Review all addresses,
pose quantization, effect lifetimes, color and timing assumptions before
adapting this to v9. Raw numeric samples go to a temporary file. JSON
goes to stdout and build messages to stderr. Check the exit status and
`passed`. A failed setup can stop before JSON exists. Monitor failures
exit 1 and retain the first offending step and a sample at detection for
threshold checks. `runner` covers early exit, timeout, missing observations
and missing save confirmation. Timing is machine-dependent.

| Detector | Trigger and limitations |
| --- | --- |
| Connection and pose | Unexpected inactive session, invalid role, frame skew over two or remote X/Y absent from 16 recent peer samples for 12 consecutive steps. Uses eight-unit quantization. Repeated positions can hide drops. |
| Enemy | 60 consecutive steps of HP or round/mode disagreement, or live patrol X divergence over 48 quarter-pixels. Local energy is independent and must stay within 1–199. |
| Effects | All 16 local and remote slots. Reject invalid kinds, TTL above 22 (70 for bombs) or a live remote effect over 96 steps after its peer slot was last active. Rapid slot reuse can mask stale effects. |
| Remote suit | 30 consecutive eligible steps without render readiness or without the tinted color in a 40×56 box at the smoothed camera-relative position. Pixel comparison skips edges and close overlap. Color is a heuristic. |
| Memory and sprites | Sample shadow OAM count (limit 128), current SP in 03006800–03008000 and zero tail 03006680–030067FF. These observations cannot catch all transient writes, IRQ stack depth or per-scanline overflow. |
| Performance | Report median, p95, p99 and maximum process CPU microseconds for advancing both cores, plus run wall time. This measures host cost, not hardware frame budgets. |

## Hot-attach probe and negative control

With `--detach`, halfway through the run the guest link driver is removed
for 150 steps. Both cores continue independently. A fresh guest driver
then joins the existing coordinator without writing game memory or SIO
registers. The harness now checks for a missing guest mode notification
after attach and uses the [same guarded refresh as v11](stress_v11.md).
Use `--raw-detach` instead of `--detach` to disable the refresh and
reproduce the original failure. The test waits 180 steps for automatic recovery, then has P2
exit and re-enter even if automatic recovery failed. Times in `cable` are
relative to removal. A successful fallback does not erase the failure.

Before the harness fix on v8 at 149ca60, seeds 8001 and 8002 with the lengths and offsets above
both produced `cable.automatic`. Both timers had expired by ages 30 and
32 respectively. Just before P2 exited at age 330, SIOCNT was 0x6003 on
P1 and 0x601f on P2. The host ready bit was clear. Both reconnected at
age 632 and both save comparisons passed in each test. With the refresh,
both seeds reconnected automatically at age 159, before the manual
fallback. No ROM changes were required. Desktop and hardware behavior
remain unverified. Track on [issue #6](https://github.com/Algernon132/Fusion/issues/6).
