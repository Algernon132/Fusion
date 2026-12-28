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

The first build downloads and verifies the same mGBA source archive as the linked tests. To work offline, stage that archive at `build/desktop/mgba.tar.gz`. Build one target at a time. The Windows output is `dist/Fusion-Overdrive-Desktop.zip`. Keep generated headers, executables, ROMs and archives local. No user game image belongs in the repository or release package.

## How it works

- `generate.py` calls the existing v16 patch builder and emits only patch records and the input fingerprint into a private header. Rebuild after any change to v16. Both build time and runtime require a verified clean input.
- `session.c` verifies the selected file, patches a memory buffer and gives each core an independent memory-backed image and save. It never opens a save path. A single session owns the process. Restart the app to reset it.
- The frontend supplies separate inputs. During startup the session pulses the real title and file-select controls until the handshake completes. It then stops automating input. Both cores advance cooperatively, including across waits for serial completion. A bounded scheduler reports a stall rather than spinning forever.
- `windows.c` displays both native 240 x 160 buffers, plays P1 audio only, and pauses on focus loss. Neither screen has a separate game clock. The title bar and Escape end both sessions.
- `smoke.c` runs the same session code without Windows. It checks that only the guest moves on guest input, the views differ, and the first host-led crossing completes with matching loaded tokens. A nonzero exit means failure. This does not validate presentation, audio output or physical controllers.

## Next experiment

Keep this linked session as a comparison path. First capture native area, room, pose, equipment and visit identity at the same frame boundary on both cores. Compare with received snapshots before allowing writes. Then prototype a separate desktop-only transport for poses, leaving native input, physics and shared story changes under one owner each. Do not let the link IRQ and a host coordinator write the same mailbox. Preserve the independent guest movement and corridor smoke checks when changing transport.

The desktop preview inherits v16 campaign limits, including host-led transitions, the 31-ID route table and no durable checkpoints. It adds no network service.
