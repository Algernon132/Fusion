# F14 • Integration QA matrix

This is a living test plan, not a release approval. A pass applies only to
the exact build, setup and scenarios recorded with it. Unrun, blocked and
not applicable are not passes. Update this matrix and link evidence as
features land; log defects on the responsible issue rather than weakening a
gate. The release gate still requires the complete campaign and recovery
checks in [ROADMAP.md](../ROADMAP.md).

## Evidence tiers and current baseline

| Tier | Scope and evidence | Current status and limits |
| --- | --- | --- |
| ROM-independent | `python -m unittest discover -s tests -v`; also run with `python -O`. CI runs both on Linux and Windows with Python 3.10 and 3.12. | The suite tests patch layout/digests, modeled v3/v4 SIO, native hook wrappers and the unintegrated F03 reference model. It does not execute a clean game or prove real-link behavior. CI results are per commit, not assumed here. |
| Private build | Verify the clean US 8 MiB input's SHA-1 against `build.py`, then build v4 and compare outputs with the [F01 guide](../tests/README.md). | A private input and v4 build matched the F01 digests at `00c7bb4ee6c973f3aebc4888b9569af9529a420e`; see the run record below. |
| Linked emulator | Run the pinned F01 two-core mGBA procedure on a private build, recording emulator version, revision and results. | The scripted mGBA 0.10.5 run passed at `00c7bb4ee6c973f3aebc4888b9569af9529a420e`. It is not a visual, full-campaign, unplug or hardware test. Repeat on the candidate build. |
| Desktop visual/input | Follow the F01 desktop checklist with two linked instances and separate saves. | Not established by the scripted core test. Record per-step results and controller bindings. |
| Physical hardware | Record both devices, cartridges, cable, build, setup and scenarios. | No physical-link result is established. Do not equate emulator timing or compatibility with hardware. |

CI must not use a game image, BIOS, save, game-derived asset or secret.
Never upload those files or patched builds as CI artifacts. The no-ROM
suite assembles original patch source and uses synthetic data; it is not
a substitute for local build and linked testing.

### F14 baseline run, 2026-12-27

At commit `00c7bb4ee6c973f3aebc4888b9569af9529a420e`, Windows Python
3.12.2 verified the supplied input's size and SHA-1, all ten native hook
call targets, and both v4 build digests against the F01 guide. The input
SHA-1 also matched after the build. The pinned linked-core runner passed
under WSL2 Ubuntu 22.04.3, GCC 11.4.0, CMake 3.22.1 and mGBA 0.10.5:
story start, menu, room, reciprocal movement, guest exit/timeout,
rejoin, title and both save comparisons. This was scripted core execution,
not a desktop visual/controller test, cable-unplug test, full campaign,
performance measurement or physical-hardware validation. The Windows and
Linux CI matrix also passed on this commit. No game files were uploaded.

### F14 link measurement, 2026-12-27

At `d4ed165751d9e523d829e59c9ed592080faa4d0f`, the same private v4
build and WSL2/mGBA setup passed the linked test with and without
profiling. Two instrumented runs produced identical private traces. Each
60-frame interval had 120 observed host-completed exchanges, or 2 per
frame; this is not usable payload throughput or a vNext budget.

| Scripted interval | Sampled source X changes | Matched peer X changes | Sampled delay, frames | Peer timer range |
| --- | ---: | ---: | --- | --- |
| Host movement and settling, frames 360–419 | 28 | 8 | 4–6, mean 4.25 | 114–120 polls |
| Guest movement and settling, frames 420–479 | 21 | 1 | 7, one observation | 62–120 polls |

During the guest interval, the observed guest words had tags 0/1/2/3
98/10/6/6 times respectively; the host interval's tags were 30/30/30/30.
The host-completed exchange stream is not the same as the set of words the
game polled, so these counts do not establish packet loss or its cause.
Both sampled sender pose and Y were within the v4 receiver's respective
limits throughout these windows. This does not check all rejection
conditions or prove what was received. Sparse guest observations warrant
follow-up under F03/F05; the F01 checkpoint assertions alone do not prove
smooth remote movement. Sampling can miss transient positions and can
observe the cores at different points in a frame; these delays are not
per-packet or physical-hardware latencies.

## Regression matrix

| Area | Minimum scenario and evidence | Gate/status |
| --- | --- | --- |
| Build and patch boundaries | Both test commands; verify clean input and compare v4 ROM/IPS digests privately; reject wrong revisions and overlapping records. | ROM-free checks automated; private build required per release candidate. |
| Solo and saves | Disposable story slots before/after co-op; compare both saves, then reopen and play solo. Include intro, menu and progression across supported areas. | F01 covers a new-file setup and save comparisons only; later progression remains unverified. |
| Link and movement | Both endpoints enter, move independently, observe remote pose, exit, time out and re-enter; distinguish modeled faults, linked cores and visual checks. | F01 covers scripted v4 core scenarios; visuals and controller checks need separate evidence. |
| Transport and recovery | Version mismatch, loss, corruption, delay, duplicates, reorder, queue pressure, retry exhaustion, disconnect and stale session/room traffic; record convergence or safe abort. | F03 model tests cover selected cases, not the game runtime. Repeat in linked emulator and on hardware when implemented. |
| Room transitions | Both-ready barrier, different camera positions, interrupted loads, safe spawns and repeated crossings. | Not implemented/verified as an integrated co-op feature. |
| World, combat and progression | Both players interact with actors, attacks, damage, pickups, gates and bosses; verify one authoritative outcome and no duplicate effects. | Not implemented/verified in v4. Test feature-specific cases as F06–F11 land. |
| Checkpoints and UX | Co-op save isolation, interrupted writes, restart/recovery, pause and clear status/error feedback. | Not implemented/verified as a complete feature. Include existing story saves and failure paths. |
| Full run | Fresh co-op start through the ending, required upgrades and encounters, recoverable interruptions, no blocking divergence and repeatable recovery. | Release gate open; single-room v4 is not a campaign pass. |

## Profiling and resource gates

F02 grants **no** new RAM, ROM, graphics or timing budget. For each
candidate, record the measurement method, revision, scenario, peak,
units, limits and margin. A missing measurement or an unreviewed limit
is unknown, not spare capacity. Coordinate any allocation or hook changes
with F02 and the affected owner.

| Resource | Required measurements | Current state |
| --- | --- | --- |
| Link | Exchanges per video frame, usable payload throughput, end-to-end event latency and retry behavior during movement, load and faults. | The [optional v4 profiler](../tests/README.md#optional-v4-link-measurements) samples completed emulator exchanges and X changes; it does not measure vNext traffic, critical events or hardware. |
| CPU and interrupts | Frame/VBlank worst-case cycles and IRQ latency under rendering, transfer and recovery load. | No measured margin; emulator and physical results must be labeled separately. |
| Stack and memory | Main/IRQ stack high-water marks, IWRAM/EWRAM ranges, alignment, lifetimes and overlap against the F02 ledger. | No new storage or stack margin verified. |
| Graphics and DMA | OAM high-water count, descriptor lengths and source/destination bounds, VRAM/palette spans, DMA3 ownership and VBlank duration. | F02 identifies unbounded descriptor/OAM assumptions; do not infer safety from the v4 envelope. |
| Patch space | Validated record ranges, overlaps, hook destinations and output size for each release. | v4 has automated reservations; future releases need independently reviewed maps. |

## Recording a run

Attach a concise report to the relevant issue or PR: commit SHA and build
version; OS, Python and emulator/hardware versions; test tier and exact
commands or scenario; input revision/hash verification; outcome for each
case; first failure; and untested items. Include measured units and setup
for profiling. Keep ROMs, saves, captures and game-derived data local; do
not paste private paths or upload private artifacts. A failed or skipped
test must remain visible until retested on a later identified revision.
