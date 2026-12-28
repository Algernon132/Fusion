# Local co-op desktop preview

[Player guide and controller map](Play.txt) · [Existing campaign route](../README.md#release-history)

This branch embeds two mGBA 0.11.0 cores in a single process. The Windows x64 frontend runs without Python or a separate emulator. It takes the original US ROM at launch. The normal GBA build and default version are unchanged.

## Build from Linux

Use Python 3.10+, a C toolchain, Make, CMake, curl, sha256sum and tar. For the Windows target use the Zig 0.13.0 Python distribution. Run from the repository root.

```sh
python -m pip install -r requirements.txt
python -m pip install ziglang==0.13.0
bash desktop/build.sh smoke /path/to/clean.gba
bash desktop/build.sh campaign /path/to/clean.gba
bash desktop/build.sh windows /path/to/clean.gba
```

The first build downloads and verifies the same mGBA source archive as the linked tests. To work offline, stage that archive at `build/desktop/mgba.tar.gz`. Build one target at a time. The Windows output is `dist/Fusion-Overdrive-Desktop-04.zip`. Keep generated headers, executables, ROMs and archives local. No user game image belongs in the repository or release package.

## How it works

- `generate.py` calls the existing v16 patch builder and emits only patch records and the input fingerprint into a private header. Rebuild after any change to v16. Both build time and runtime require a verified clean input.
- `session.c` verifies the selected file, patches a memory buffer and gives each core an independent memory-backed image and save. It never opens a save path. A single session owns the process. Restart the app to reset it.
- The frontend supplies separate inputs. During startup the session pulses the real title and file-select controls until the handshake completes. It then stops automating input. Both cores advance cooperatively, including across waits for serial completion. A bounded scheduler reports a stall rather than spinning forever.
- `windows.c` displays both native 240 x 160 buffers, plays P1 audio only, and pauses on focus loss. Neither screen has a separate game clock. The title bar and Escape end both sessions.
- `smoke.c` runs the same session code without Windows. It checks that only the guest moves on guest input, the views differ, and the first host-led crossing completes with matching loaded tokens. A nonzero exit means failure. This does not validate presentation, audio output or physical controllers.

## Direct partner rendering (Preview 02)

F2 switches poses, projectile effects and damage between direct and cable modes during a session. F3 stacks the screens and F11 toggles borderless fullscreen. The direct path forwards full quarter-pixel coordinates and the existing supported pose/frame combinations. Unsupported animations keep the standing fallback.

The desktop-only assembly captures the local player before swapping graphics contexts. Between frames, `poses.c` reads both captures, checks peer freshness, native room, local gameplay state, matching visits and transition guards, then writes one incoming pose per endpoint. The renderer consumes a sequence at most once. Invalid or missing samples fall back to the linked renderer. The existing link still supplies the session, route requests, enemy position reports and backup combat and pose data.

### Memory ownership

All addresses below are Link Mode IWRAM on the desktop build only. Menu initialization clears the region. No coordinator writes target the original decoder or native player state.

| Address | Contents | Writer |
|---|---|---|
| 030060EC–EF | Route report, bit 31 direct, bit 30 valid source, low five bits request or readiness | Desktop coordinator |
| 030060F0–F3 | Host actor X/Y, two halfwords | Desktop coordinator |
| 030060F4–F7 | Actor ID and visit, cleared before publishing each frame | Desktop coordinator |
| 030060F8–FF | Counts of applied guest positions and accepted direct requests | ARM guest |
| 03006694–97 | Peer visit, with arrival bit gated on joint agreement | Desktop coordinator |
| 03006698–9B | Complete effect batch ready | Coordinator sets, renderer consumes |
| 0300669C–9F | Visit, actor ID and cumulative peer damage | Desktop coordinator |
| 030066E0–EF | X/Y, pose, frame, aim, suit flag, facing, visit, publication sequence | ARM draw hook before peer swap |
| 030066F0–F7 | Packed X, Y, motion and visit, four halfwords | Desktop coordinator |
| 030066F8–FB | Pending sequence, zero means no override | Coordinator publishes last, renderer clears after read |
| 030066FC–FF | Last consumed sequence | ARM renderer |
| 03006700–FF | Sixteen render-only effect records | Coordinator publishes, ARM draws |

The smoke test switches to cable poses and back, checks the direct read counter stops and resumes, looks for tinted partner pixels on both screens and verifies the first corridor arrival. The counter measures renderer reads, including characters subsequently culled offscreen. It does not measure input latency.

## World coordination (Preview 03)

- **Door agreement** runs in both modes. The host still chooses a supported exit using v16. The desktop reads both native location halfwords and reset markers between frames. It withholds the loaded bit until the complete numbered visits and locations match. A temporarily missing marker, a selection by itself or a previous visit cannot satisfy that check. The existing gameplay watchdog remains local. Entrance placement and joint timeout recovery remain open.
- **Shots** use the existing native primary projectile scan. Each batch replaces all 16 remote effects, including removals. Only the sender runs native collision. The renderer discards superseded cable predictions so they cannot reappear after F2. The test covers Power Beam fire. Missile and bomb visuals still need playtesting.
- **Damage** takes the higher cumulative contribution for the current actor and visit. Duplicate serial reports therefore do not count twice. This targets Hornoad and Arachnus. Only Hornoad has desktop campaign test coverage. Preview 04 adds a direct movement path.
- **Campaign test** uses controller inputs shared with the linked harness. On the first crossing it injects an old visit and withholds the guest reset marker for one tick. It then checks eight arrivals through Quarantine Bay, guest-only damage, host Power Beam sprite entries, effect expiry after switching to cable mode, and the second briefing after eleven arrivals. Test-only memory edits are confined to the campaign runner.

## Missile Data and the outage (Preview 04)

The original link still establishes the session. In direct mode the coordinator forwards station readiness and a pending host selection between frames. Only a matching native location and equal tokens, or a pending selection exactly one visit ahead, can validate a report. The guest checks the local edge and expected token. The host waits for guest commitment and both cores still require joint arrival. F2 keeps cable reports available for comparison.

The guest applies both host coordinates together for an active slot 2 Hornoad or Arachnus in the same visit. Native AI, animation and collision still run on each side. In the scripted Hornoad approach, frames 3100 through 3400, the mean Euclidean separation fell from 4.19 to 0.21 pixels versus Preview 03 with the same inputs. This measures sprite coordinates, not latency or AI agreement.

The desktop graph follows Navigation 3 to room 39. The frozen GBA graph names shaft 40 as the terminal. The unsupported west branch is disabled on desktop. Room 74 replaces lobby 13 after the outage. They share a route token after a supported exit comparison at build time. Arrival checks still compare the actual native locations. The Operations lifts use left landings. Both games must leave the download stance with event 7 and missiles before the host can depart. This also resets station readiness for the return briefing.

The campaign test now checks 27 arrivals from the ship through the outage to Arachnus, including a host exit attempt while the guest remains on the terminal. The arena uses the reveal landing from practice because the upper corridor has a one-way wall. Campaign entry bypasses practice supplies and healing. The landing, lift placement and Select shortcuts are temporary. This is a route through the early game, with a 31-token limit and no persistent checkpoint. The next combat milestone is a verified defeat, Core-X reward and Morph Ball exit on both instances.

The test stops during the opening missile volley while the link is live. A longer trial with uneven damage showed the survivor losing link freshness when the other game entered native death. A separate movement pattern also lost pairing near the reveal. Investigate the per-core gameplay poll and native KO path before treating this as a repeatable full fight. Restart the app if the session stalls.
