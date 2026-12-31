# Local co-op desktop preview

[Player guide and controller map](Play.txt) · [Existing campaign route](../README.md#release-history)

This branch embeds two mGBA 0.11.0 cores in a single process. The Windows x64 frontend runs without Python or a separate emulator. It takes the original US ROM at launch. The normal GBA build and default version are unchanged.

## Preview 07 · Primary campaign build

In Direct mode the campaign now runs from the ship through Arachnus, the shared Core-X and Morph Ball reward to the first atmospheric stabilizer and onward to Sector 1 room 32. The second stabilizer fight still needs validation. The elevator works in both directions. [Play.txt](Play.txt) lists temporary shortcuts, some of which bypass scenes. F4 shows each player's area, room, story event, visit, stabilizer mask and Morph Ball flag. Stay in Direct mode for shared objectives.

### Recovery

The app captures one automatic checkpoint on the first eligible gameplay frame of a new visit. A knockout on either side restarts both from that point. F8 does the same on demand. F5 keeps one independent bookmark and F9 returns both players to it, replacing the automatic point on the next eligible frame. Neither slot persists after exit.

A point requires matching area, room, story event, completed visit (or initial ship), two live players, no pending request and an established pair. This guards transitions but does not guarantee a tactically safe position. Keep a bookmark before difficult encounters. The app saves both mGBA state buffers, extra renderer and link state, and desktop timing, pose and world counters. Capture publishes only a complete pair. Failed restoration stops advancement. The event queue fix in `checkpoint.c` depends on mGBA 0.11.0 internals. Check pool termination and repeat the rewind tests before changing that dependency.

### Adding areas

Run `python campaign_catalog.py clean.gba` for coverage or add `--json` for a local geometry export. Keep ROM-derived exports out of source control. The desktop build validates 890 directed doors in 381 rooms with exits, including 34 cross-area records. Each door is identified by area and local index. Cross-area links require a unique reciprocal record, including links to index zero. Treat this as base geometry. Native story events can redirect those exits.

Main Deck uses its original room table. Other areas use (area, room) pairs in the generated lookup. Sector 1 room 0 and the ship have distinct route tokens. Add reviewed routes and door keys in `campaign_route.py`. The generator checks both endpoints against the native catalog. Use `DESKTOP_REDIRECTS` for event changes such as lobby 13 becoming 74. Only use the elevator loader for type 0x51, since the ordinary loader ignores it. The two lift landings need side platforms. Check both directions and idle there before extending the route.

### Next milestones

1. Verify the ceiling target in room 32, then expand the route toward Charge Beam. Check mixed stabilizer bits on return.
2. Replace shortcuts with native triggers and restore skipped scenes. Check backtracking after event changes.
3. Introduce versioned campaign saves with inventory and event reconciliation. Keep emulator checkpoints local to their running session.

## Build from Linux

Use Python 3.10+, a C toolchain, Make, CMake, curl, sha256sum and tar. For the Windows target use the Zig 0.13.0 Python distribution. Run from the repository root.

```sh
python -m pip install -r requirements.txt
python -m pip install ziglang==0.13.0
bash desktop/build.sh smoke /path/to/clean.gba
bash desktop/build.sh campaign /path/to/clean.gba
bash desktop/build.sh windows /path/to/clean.gba
```

The first build downloads and verifies the same mGBA source archive as the linked tests. To work offline, stage that archive at `build/desktop/mgba.tar.gz`. Build one target at a time. The Windows output is `dist/Fusion-Overdrive-Desktop-07.zip`. Keep generated headers, executables, ROMs and archives local. No user game image belongs in the repository or release package.

## How it works

- `generate.py` calls the existing v16 patch builder and emits only patch records and the input fingerprint into a private header. Rebuild after any change to v16. Both build time and runtime require a verified clean input.
- `session.c` verifies the selected file, patches a memory buffer and gives each core an independent memory-backed image and save. It never opens a save path. A single session owns the process. Restart the app to reset it.
- The frontend supplies separate inputs. During startup the session pulses the real title and file-select controls until the handshake completes. It then stops automating input. Both cores advance cooperatively, including across waits for serial completion. A bounded scheduler reports a stall rather than spinning forever.
- `windows.c` displays both native 240 x 160 buffers, plays P1 audio only, and pauses on focus loss. Neither screen has a separate game clock. The title bar and Escape end both sessions.
- `smoke.c` runs the same session code without Windows. It checks that only the guest moves on guest input, the views differ, and the first host-led crossing completes with matching loaded tokens. A nonzero exit means failure. This does not validate presentation, audio output or physical controllers.

## Direct partner rendering (Preview 02)

F2 switches poses, projectile effects and damage between direct and cable modes during a session. F3 stacks the screens and F11 toggles borderless fullscreen. The direct path forwards full quarter-pixel coordinates and the existing supported pose/frame combinations. Unsupported animations keep the standing fallback.

The desktop-only assembly captures the local player before swapping graphics contexts. Between frames, `poses.c` reads both captures, checks peer freshness, native room, local gameplay state, matching visits and transition guards, then writes one incoming pose per endpoint. The renderer consumes a sequence at most once. Invalid or missing samples fall back to the linked renderer. The link still establishes the session and provides fallback combat and pose data. Door requests always use the desktop coordinator.

### Memory ownership

All addresses below are Link Mode IWRAM on the desktop build only. Menu initialization clears the region. No coordinator writes target the original decoder or native player state.

| Address | Contents | Writer |
|---|---|---|
| 030060EC–EF | Route report, bit 31 direct, bit 30 valid source, bit 29 single-use heartbeat, bit 28 same-visit direct effects, bit 27 native banner, low byte request or readiness | Desktop coordinator |
| 030060F0–F3 | Host actor X/Y, two halfwords | Desktop coordinator |
| 030060F4–F7 | Actor ID and visit, cleared before publishing each frame | Desktop coordinator |
| 030060F8–FF | Counts of applied guest positions and accepted direct requests | ARM guest |
| 03006694–97 | Peer visit, with arrival bit gated on joint agreement | Desktop coordinator |
| 03006698–9B | Complete effect batch ready | Coordinator sets, renderer consumes |
| 0300669C–9F | Visit, actor ID and cumulative peer damage | Desktop coordinator |
| 030066D0–D3 | Visit in bits 0–15, route in 16–23, loaded flag in 24 | ARM route dispatcher |
| 030066E0–EF | X/Y, pose, frame, aim, suit flag, facing, visit, publication sequence | ARM draw hook before peer swap |
| 030066F0–F7 | Packed X, Y, motion and visit, four halfwords | Desktop coordinator |
| 030066F8–FB | Pending sequence, zero means no override | Coordinator publishes last, renderer clears after read |
| 030066FC–FF | Last consumed sequence | ARM renderer |
| 03006700–FF | Sixteen render-only effect records | Coordinator publishes, ARM draws |

The smoke test switches to cable poses and back, checks the direct read counter stops and resumes, looks for tinted partner pixels on both screens and verifies the first corridor arrival. The counter measures renderer reads, including characters subsequently culled offscreen. It does not measure input latency.

## World coordination (Preview 03)

- **Door agreement** runs in both modes. The host still chooses a supported exit using v16. The desktop reads both native location halfwords and reset markers between frames. It withholds the loaded bit until the complete numbered visits and locations match. A temporarily missing marker, a selection by itself or a previous visit cannot satisfy that check. The existing gameplay watchdog remains local. Entrance placement and joint timeout recovery remain open.
- **Shots** use the existing native primary projectile scan. Each batch replaces all 16 remote effects, including removals. Only the sender runs native collision. The renderer discards superseded cable predictions so they cannot reappear after F2. The test covers Power Beam fire. Missile and bomb visuals still need playtesting.
- **Damage** takes the higher cumulative contribution for the current actor and visit. Duplicate serial reports therefore do not count twice. This targets Hornoad and Arachnus. The campaign runner exercises both. Preview 04 adds a direct movement path.
- **Campaign test** uses controller inputs shared with the linked harness. On the first crossing it injects an old visit and withholds the guest reset marker for one tick. It then checks eight arrivals through Quarantine Bay, guest-only damage, host Power Beam sprite entries, effect expiry after switching to cable mode, and the second briefing after eleven arrivals. Test-only memory edits are confined to the campaign runner.

## Missile Data and the outage (Preview 04)

The original link still establishes the session. In both modes the coordinator forwards station readiness and a pending host selection between frames. Only a matching native location and equal tokens, or a pending selection exactly one visit ahead, can validate a report. The guest checks the local edge and expected token. The host waits for guest commitment and both cores still require joint arrival. F2 keeps cable reports available for comparison.

The guest applies both host coordinates together for an active slot 2 Hornoad or Arachnus in the same visit. Native AI, animation and collision still run on each side. In the scripted Hornoad approach, frames 3100 through 3400, the mean Euclidean separation fell from 4.19 to 0.21 pixels versus Preview 03 with the same inputs. This measures sprite coordinates, not latency or AI agreement.

The desktop graph follows Navigation 3 to room 39. The frozen GBA graph names shaft 40 as the terminal. The west branch requires the post-boss briefing. Room 74 replaces lobby 13 after the outage. Preview 05 gives them separate tokens. Arrival checks still compare the actual native locations. The Operations lifts use left landings. Both games must leave the download stance with event 7 and missiles before the host can depart. This also resets station readiness for the return briefing.

The campaign test now checks the first 27 arrivals from the ship through the outage to Arachnus, including a host exit attempt while the guest remains on the terminal. The arena uses the reveal landing from practice because the upper corridor has a one-way wall. Campaign entry bypasses practice supplies and healing. The landing, lift placement and Select shortcuts are temporary.

## Regression checks

The smoke runner rewinds across the first door, crosses again and recalls the bookmark a second time. The campaign runner tests delayed arrival, guest damage, the missile download gate and the separate outage ID. It then triggers a native knockout, restores the pair, combines two contributions against Arachnus, checks slot 2 changes to ID 63 on both sides and retries again. The direct heartbeat is consumed once per desktop step after the initial cable handshake. Busy serial traffic during simultaneous fire previously caused the decoder to time out even when both players were alive. The heartbeat prevents that timeout in direct mode. F2 cable comparison still uses the original serial timeout.

### Preview 06 regression

The post-boss shell uses the active secondary attached to slot 2 during event 9, after the Arachnus encounter is armed. The coordinator counts native HP decreases since its previous joint write. Once one player has advanced to event 10, the other game receives the native pickup contact only in the exposed pickup pose. Each game handles its own equipment change, refill and message. Departure waits for both rewards and the end of the messages. Shell state is checkpointed with the visit.

The runner checks a guest-first pickup, both refills, use of Morph Ball in Sector 1, and a return to the Main Deck with a retry on the lift landing. After a door clears the serial pose latch, a fresh direct pose can now drive rendering. The initial handshake and cable comparison still require serial data.

Use `FUSION_ROM=/path/to/clean.gba python -m unittest discover -s tests -p 'test_campaign*.py'` for catalog, redirect and frozen graph checks.

### Preview 07 objective handling

The eastern branch adds native Sector 1 rooms 3, 4, 5, 6 and 32. All ten new directed edges require event 14 or later. The test approaches the first fan from room 5 via a shortcut. It does not establish a continuous shortcut-free route.

In Direct mode, `world.c` follows the active parasite's parent slot to identify the fan independently on each core. Shared HP starts at 21 for a new visit and fan. Each step adds both games' decreases since the last joint value. A terminal hit can advance one engine before the other. While one native online bit differs, the partner's matching parasite enters its own death handler. The coordinator never writes the story event or the online mask at 030006AE. A persistent mismatch blocks departures. F8 restores the room checkpoint if needed.

F4 prints S followed by the native five-bit mask in hex. S01 means the first fan is running, S03 means the first two are running. This tracks session progress only. Automatic and manual checkpoints include the damage accumulator alongside both native game states.

The smoke target runs synthetic tests for both owners, all five parent IDs, stale visits and simultaneous damage. The paired campaign runner exercises three guest-only hits in room 4, checks the mask in room 32, then returns to check the original fan. Other enemies in these rooms still run locally.

During a native message in either stabilizer room, the game reuses the partner and badge tiles for text. The desktop route report reserves those tiles on both screens, suppresses extra drawings and holds exits until the message clears. The local player and the session remain active.
