# F01 • Reproducing the v4 baseline

Independent run on 2026-12-27, Debian 13 x86-64, patch source
`1c64d0a4e2457bc5b644686530d37119837428c3`. The original tester's
settings are unknown. These results describe the run below.

| Check | Evidence | Limits |
| --- | --- | --- |
| Build and modeled SIO | 13 tests passed, including v2/v3 checks and a pinned v4 IPS digest | Unicorn executes packet code with synthetic registers |
| Two linked mGBA 0.10.5 cores | Passed twice locally and once via a fresh source build | Scripted keys and state checks, no visual assertions |
| Desktop multiplayer | Checklist below, not run here | Verify rendering, focus and real input bindings separately |
| Physical GBA pair | Not run | No hardware timing or cable compatibility claim |

## ROM-independent checks

From the checkout root with Python 3.10+ (tested with 3.12.16):

```sh
python -m pip install -r requirements.txt
python -m unittest discover -s tests -v
mkdir -p dist
PYTHONPATH=. python tests/test_coop.py > dist/v4.jsonl
sha256sum dist/v4.jsonl
```

Expected 180 LF-terminated JSON lines, SHA-256
`3c77fc740bae2b93852809d7f405c5dcab805f4616811baa0f088709d0d54cb5`.
The trace uses synthetic inputs only. Each one-based tick polls guest then
host once. The game may poll more than once per video frame. A transfer
delivered at the end of a tick becomes visible on the next poll.

- `kind` is `modeled-v4`. Arrays are in host, guest order.
- `sent` and `delivered` are pairs of unsigned 16-bit words or null for no
  new send or completion. `busy_left` counts additional busy polls.
- `timers` and `snapshots` give each receiver's remaining polls and last
  committed four tagged words after polling. A zero timer makes the old
  snapshot stale even when its bytes remain.
- `event` normally reads `transfer`. Both X inputs change at tick 13.
  Tick 14 drops the entire completion, so both sides retry. Tick 19 flips
  bit 3 of the guest word. Tick 24 delays the pair for three polls
  (busy at 25–26, release at 27). Ticks 41–165 disconnect both sides.
  Reattachment starts at 166. Neither one-way loss nor jitter is modeled.

## Actual linked cores • local ROM required

Use a private checkout and your own supported US input. The following
commands use a POSIX shell on Linux, GCC/G++ (tested with 14.2), Make,
CMake (3.31.10), curl, tar, gzip, xz and GNU coreutils. The runner fetches
and checks pinned mGBA and inih source archives from Debian, builds in a
temporary directory and removes it on exit. Allow network access to
deb.debian.org and use an executable temporary filesystem.

```sh
python build.py /path/to/clean.gba --version 4
sh tests/run_linked_v4.sh
```

| File | Expected digest |
| --- | --- |
| Clean US AMTE, 8 MiB, SHA-1 | `ca33f4348c2c05dd330d37b97e2c5a69531dfe87` |
| v4 GBA, SHA-256 | `5e2fd0c8b9b775c131cf68bc8ec05dbcf4fca2d1a84546092cc8d8e0cfaede4f` |
| v4 IPS, SHA-256 | `9740a42f8a5888c7cf695adecb4bb6982ca988a43cc4d835ba22e3cdb5aef842` |

The runner rejects a different build. It uses two independent GBA cores
with software video buffers, built-in BIOS emulation, private in-memory
saves and mGBA's GBASIOLockstep driver for multiplayer and normal serial
modes. Keep both registrations. An exploratory multiplayer-only setup
with different scheduling failed guest re-entry. The runner supplies
scheduling callbacks and keys, never writes packets or game memory.
Internal mGBA structures depend on build flags, so use the pinned build.

Each core boots for 180 frames, resets and pulses Start for 1,500 frames
to begin a story before resetting again. A blank two-boot control changed
48 save bytes even without Link Mode. The story setup checks for more
changes and the story starting position. This exercises a new file,
not late-game progress.

The linked script runs 1,150 frame steps (about 19 seconds of emulated
time). P1 is the host, P2 the guest. Both receive direct GBA key masks.
Start, Down, Right and A are selected by menu state during the first
four steps of each 30-step interval. Unspecified gameplay inputs are idle.

| Step | Expected observation or action |
| --- | --- |
| 180, 272 | Capture both saves on SAMUS DATA, then check LINK MODE selected |
| 360 | Area 2 room 18, live reciprocal X positions 0x400 and 0x300 |
| 360–389, 420 | P1 Right, then both see P1 at 0x4fc with P2 stationary |
| 420–449, 480 | P2 Left, then both see P2 at 0x25e with P1 stationary |
| 480–485, 570 | P2 Start+Select, P1 remains in Link Mode with expired timer |
| 930 | P2 has re-entered via the menu, both timers live and positions match again |
| 960–965, 1050, 1140 | Both Start+Select, check reset, then return to SAMUS DATA and compare each 32,768-byte save with its own baseline |

Expect four reciprocal-position messages and a final PASS on stderr.
Any failed assertion, build error or timeout is a failed run. This
interruption tests guest exit and re-entry, not unplugging a cable.

### Optional v4 link measurements

After building v4, use a **new** private output path under `dist`:

```sh
sh tests/run_linked_v4.sh dist/v4-metrics.jsonl
python tests/link_metrics.py dist/v4-metrics.jsonl
```

The runner refuses to overwrite an existing metrics file. It records
one local sample after each scripted frame 360–479. The JSONL contains
game-state observations and must remain private; do not commit, upload
or publish it. The analyzer accepts only this complete, ordered window.
It reports each 60-frame movement-and-settling interval separately.

The exchange count observes the host mGBA lockstep callback after the
multiplayer transfer returns to idle and the host finishes; it is not
a count of accepted game snapshots or useful payload bytes. The captured
wire words are summarized by tag and consecutive repeated tags, not
decoded as accepted packets: the game can poll less often than transfers
finish. Position
delay is the difference between the first sampled local X and the first
subsequent sampled peer committed X with the same value. Only unambiguous
values seen in the window count. Samples may miss intermediate values or
observe the two cores at different points in their frames; zero frames
does not imply zero real latency. The report includes sampled source
changes, matched and unmatched peer changes, receiver timer range and
sampled sender pose/Y values that the v4 receiver would reject. Those
sender values are not proof of what the peer actually received. This is
not a per-packet latency, rendering, reliable-event or hardware benchmark.

For the PowerShell/WSL invocation below, append the metrics path as an
argument to `sh`, using the Linux path syntax shown here:

```powershell
python -c "import pathlib, subprocess, sys; script=pathlib.Path(r'tests\run_linked_v4.sh').read_bytes().replace(b'\r\n', b'\n'); sys.exit(subprocess.run(['wsl', '--exec', 'sh', '-s', '--', 'dist/v4-metrics.jsonl'], input=script).returncode)"
python tests\link_metrics.py dist\v4-metrics.jsonl
```

### Windows with WSL2

The same runner was exercised on Windows with WSL2 Ubuntu 22.04.3, GCC
11.4.0 and CMake 3.22.1. Install the Linux prerequisites listed above
and run from a checkout accessible to WSL. In PowerShell, set the path
for the current process to your own local input; the builder accepts the
path as an argument and does not read the environment variable itself.

```powershell
$env:FUSION_ROM_PATH = 'C:\path\to\your\clean.gba'
$env:PYTHONPATH = '.'
python tests\check_v4_calls.py $env:FUSION_ROM_PATH
python build.py $env:FUSION_ROM_PATH --version 4
python -c "import pathlib, subprocess, sys; script=pathlib.Path(r'tests\run_linked_v4.sh').read_bytes().replace(b'\r\n', b'\n'); sys.exit(subprocess.run(['wsl', '--exec', 'sh'], input=script).returncode)"
```

The last command sends the checked-in runner to WSL with LF line endings;
it uses the current checkout and its private `dist` output. Compare the
hashes printed by the builder with the table above. This does not verify
visuals, actual controller bindings or physical hardware.

## Desktop smoke checklist

1. Record OS, exact mGBA Qt build, BIOS setting, commit, both ROM hashes,
   start time and bindings. Use two separate copies of the identical v4
   GBA under different names in isolated save directories. Start disposable
   story slots, close cleanly, reopen once to stabilize startup writes,
   close and record each save's SHA-256. Back up real saves elsewhere.
2. Open P1, use **File → New multiplayer window** and load P2 there.
   Disable pausing when inactive. Assign a distinct gamepad per window,
   D-pad to D-pad, south to A, east to B, shoulders to L/R, Menu to
   Start and View to Select. Verify only the intended cursor responds.
3. On both SAMUS DATA screens go down to EXIT, right to LINK MODE, A.
   Check the isolated Zazabi room, a second tinted player, no boss and
   no pause. Move P1 right, then P2 left. Jump and fire locally on each.
   Verify independent cameras and remote movement while in view. Remote
   projectiles and shared damage are outside v4.
4. Keep P1 running. Press Start+Select on P2, wait several seconds for
   the partner to disappear, then re-enter on P2. Check both avatars
   return and move again. Record any freeze and elapsed time.
5. Exit both via Start+Select. Verify title and file select. Close both
   windows, confirm both save files still exist and compare their hashes
   before playing story again. Investigate any mismatch. Reopen each
   slot and check progress and ordinary solo controls.
6. Report duration, setup, per-step pass/fail/skipped, first discrepancy
   and save comparison outcome on #1. Keep ROMs, save files, BIOS,
   captures, emulator logs and generated outputs private. Label physical
   tests separately with console, cartridge and cable details.
