# F04 • Reconnecting on the four-room v11 route

This is a two-core Linux test of the original v11 build from 59332e8
(PR #29). It keeps the ship start, normal equipment, door behavior and
protocol unchanged. Use a private clean US input. Keep ROMs, emulator
output, captures and saves out of GitHub and CI.

## Replay

Run at the checkout root with Python 3.10+, curl, tar, Make, CMake and
a C/C++ compiler. The shell runner downloads and checks the pinned
mGBA 0.11.0 source and removes the temporary build on exit.

```sh
python -m pip install -r requirements.txt
python -m unittest discover -s tests -v
python build.py /private/clean.gba --version 11
sh tests/run_linked_v6.sh 11 stress > dist/recovery.json
sh tests/run_linked_v6.sh 11 stress --offset 288 --laps 5 > dist/skew.json
# Negative control. Expect a nonzero exit on this mGBA revision.
sh tests/run_linked_v6.sh 11 stress --raw-detach --laps 1 > dist/control.json
```

Use 1–40 laps (default 5) and guest startup offset 0–299 (default 42,
in mGBA runLoop calls). The runner refuses a different GBA digest. Build
messages go to stderr. Check the exit status and JSON `passed` field.
A setup error may stop before a report exists. Missing save verification
is recorded as null. Each fault record gives the absolute frame, mode
observations, register status, timing relative to removal, and separation
in quarter pixels. `recovery_steps` counts from reattachment. The step
boundary waits for both frame counters. It is not an exact cable clock.

## Why the original test stalled

The failure in [#6](https://github.com/Algernon132/Fusion/issues/6)
is reproducible when the harness destroys and recreates a **guest
peripheral while its game remains in multiplayer mode**. The pinned
[mGBA lockstep source](https://github.com/mgba-emu/mgba/blob/0.11.0/src/gba/sio/lockstep.c)
explains the asymmetric observation.

1. GBASIOLockstepDriverReset inherits the guest's current mode. On
   SIO_EV_ATTACH the host records an unknown peer mode and sends its
   **own** mode to the guest.
2. GBASIOLockstepDriverSetMode sends a mode event only on a change.
   There is no guest mode change to report. Both local modes are 2,
   but the host still records −1 for the guest. The ready bit remains
   clear on the host (SIOCNT 0x6003 versus guest 0x601f). The ROM's
   early poll correctly refuses to start a transfer without readiness.
3. The guest driver is removed at age 0, then attached once at 150.
   After five settling steps, link_interrupt.h checks the two driver
   identities, both modes, the host's missing peer mode and an idle
   transfer. Only for that case it calls the guest driver mode callback
   with GPIO then the actual multiplayer mode. This queues normal mGBA
   notifications without advancing a game between calls. No writes to
   game RAM, ready bits or packet registers, no extra guest or reset.
   The raw control observes the same state and skips both calls.

The baseline control for v11 offset 42 still had no session after 390
steps of waiting after attach. With the callback refresh, P1 reported
0x600b, P2 0x601f and the room and session agreed at age 161. In v8 the
same intervention restored the pose link at age 159. The observed failure
is specific to the test harness and emulator hot-attach interaction.
Desktop mGBA, unplugging hardware and other failure modes remain untested.
There is no evidence here for bypassing the ROM readiness check.

## Checks and scope

Each lap follows 0 → 3 → 6 → 7 → 6 → 3 → 0 using controller input and
the existing shaft shortcuts. P2 follows P1. Detachments occur during
normal idle play, a live remote Power Beam, separation of at least 250
pixels, a pending ship departure and a native approach-to-shaft fade.
While far apart P2 moves during the outage. On a canceled request the
script resumes normal door input after recovery. It never teleports
either player or forces an old request to complete.

- The numeric trace checks one driver offline and two after reattachment,
  stable roles, timeout and clearing of pose, drawing, effects, room gate
  and pending request. It rejects a reactivated session while disconnected.
- Both peers must return to active, valid, fresh, same-room play for 30
  consecutive steps. Check the quantized remote X/Y against current peer
  positions after settling. During motion allow a history of 16 samples
  and reject 12 consecutive misses. A missing report fails the run.
- The runner checks all six arrivals, no cross-room drawing, no replayed
  remote effect during idle recovery, the shadow OAM count, original
  99 energy, internal 10 missile reserve and empty upgrade fields.
  It exits via Start+Select and compares both in-memory story saves.
- Recovery has a 540-step limit from removal. Door traversal has a
  1,000-step limit. A stall ends the test with diagnostics. It cannot
  silently pass by restarting a console.

The synthetic tests in test_recovery.py run compiled ARM routines with
modeled registers and separately inject bad monitor samples. They are
independent of the local linked runs. A clean report does not prove
arbitrary packet replay resistance, new session IDs, visual correctness
on every scanline, stack safety, or synchronized campaign state. For new
rooms recheck coordinate packing, the room list and the save/equipment
expectations before adding a new profile.

## Local reference run

On Linux with the pinned emulator, run five laps at offsets 0, 42 and
288, and one lap each at 16, 60, 80, 105, 120, 145, 175, 210, 240 and
265. This matrix completed 25 laps and 150 crossings. All 125 interruptions
recovered 11 steps after attachment with both saves unchanged at exit.
Each five-lap run logged 13,502 steps. These are observations for the
pinned build. Use the regression checks above for future comparisons.
