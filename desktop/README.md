# Local co-op desktop preview

[Player guide and controller map](Play.txt) · [Existing campaign route](../README.md#release-history)

This branch embeds two mGBA 0.11.0 cores in a single process. The Windows x64 frontend runs without Python or a separate emulator. It takes the original US ROM at launch. The normal GBA build and default version are unchanged.

## Build from Linux

Use Python 3.10+, a C toolchain, Make, CMake, curl, sha256sum and tar. For the Windows target use the Zig 0.13.0 Python distribution. Run from the repository root.

```sh
python -m pip install -r requirements.txt
python -m pip install ziglang==0.13.0
bash desktop/build.sh smoke /path/to/clean.gba
bash desktop/build.sh windows /path/to/clean.gba
```

The first build downloads and verifies the same mGBA source archive as the linked tests. To work offline, stage that archive at `build/desktop/mgba.tar.gz`. Build one target at a time. The Windows output is `dist/Fusion-Overdrive-Desktop-02.zip`. Keep generated headers, executables, ROMs and archives local. No user game image belongs in the repository or release package.

## How it works

- `generate.py` calls the existing v16 patch builder and emits only patch records and the input fingerprint into a private header. Rebuild after any change to v16. Both build time and runtime require a verified clean input.
- `session.c` verifies the selected file, patches a memory buffer and gives each core an independent memory-backed image and save. It never opens a save path. A single session owns the process. Restart the app to reset it.
- The frontend supplies separate inputs. During startup the session pulses the real title and file-select controls until the handshake completes. It then stops automating input. Both cores advance cooperatively, including across waits for serial completion. A bounded scheduler reports a stall rather than spinning forever.
- `windows.c` displays both native 240 x 160 buffers, plays P1 audio only, and pauses on focus loss. Neither screen has a separate game clock. The title bar and Escape end both sessions.
- `smoke.c` runs the same session code without Windows. It checks that only the guest moves on guest input, the views differ, and the first host-led crossing completes with matching loaded tokens. A nonzero exit means failure. This does not validate presentation, audio output or physical controllers.

## Direct partner rendering (Preview 02)

F2 switches between direct and cable poses during a session. F3 stacks the screens and F11 toggles borderless fullscreen. The direct path forwards full quarter-pixel coordinates and the existing supported pose/frame combinations. Unsupported animations keep the standing fallback.

The desktop-only assembly captures the local player before swapping graphics contexts. Between frames, `poses.c` reads both captures, checks peer freshness, native room, local gameplay state, matching visits and transition guards, then writes one incoming pose per endpoint. The renderer consumes a sequence at most once. Invalid or missing samples fall back to the linked renderer. The existing link still supplies the session, route agreement, combat, projectiles and backup poses.

### Memory ownership

All addresses below are Link Mode IWRAM on the desktop build only. Menu initialization clears the region. No coordinator writes target the original decoder or native player state.

| Address | Contents | Writer |
|---|---|---|
| 030066E0–EF | X/Y, pose, frame, aim, suit flag, facing, visit, publication sequence | ARM draw hook before peer swap |
| 030066F0–F7 | Packed X, Y, motion and visit, four halfwords | Desktop coordinator |
| 030066F8–FB | Pending sequence, zero means no override | Coordinator publishes last, renderer clears after read |
| 030066FC–FF | Last consumed sequence | ARM renderer |

The smoke test switches to cable poses and back, checks the direct read counter stops and resumes, looks for tinted partner pixels on both screens and verifies the first corridor arrival. The counter measures renderer reads, including characters subsequently culled offscreen. It does not measure input latency.

Next, compare active projectile slots against the linked copies before assigning a separate desktop projectile buffer. Keep hit detection and damage ownership unchanged until both paths agree.

The desktop preview inherits v16 campaign limits, including host-led transitions, the 31-ID route table and no durable checkpoints. It adds no network service.
