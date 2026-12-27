# Fusion Overdrive

An experimental Metroid Fusion ROM hack for the US release. This repository contains the patch-building source and development notes. Supply your own clean ROM locally. No original or patched ROMs, extracted assets, saves, or BIOS files belong in this repository.

## Build

Python 3.10+ is required. Install the pinned assembler and test dependency, then build from the repository root:

```sh
python -m pip install -r requirements.txt
python build.py "/path/to/your/clean.gba"
```

The builder checks the input is exactly 8 MiB and has SHA-1 `ca33f4348c2c05dd330d37b97e2c5a69531dfe87` (US game code AMTE). Other ROM revisions and already-patched ROMs are not supported.

The default release is v3. Outputs are `dist/Fusion-Overdrive-v3.gba` and `dist/Fusion-Overdrive-v3.ips`. Run the GBA file in mGBA or apply the IPS file to the supported clean ROM. Start a new save for initial equipment changes. Use `--version 2` for the previous release, `--version 1` to reproduce the initial proof of concept and `--out` to specify an alternative local output directory.

## Release history

### v3 – Link arena prototype

- Keeps the cinematic Start skip, Charge Beam, starting energy, starting missile capacity, and recovery changes. Wide Beam is no longer granted early.
- New startup selector offers Story Mode (original game flow) and Link Mode. This is a separate screen before the original title menu.
- Link Mode configures GBA SIO multiplayer mode at 115200 baud, waits for a valid two-device exchange, and opens a fixed-screen test room using tiles and a standing sprite referenced directly from the supplied local ROM.
- D-pad left/right moves, A jumps, Select returns to the selector. Player colors distinguish IDs 0 and 1. Sprites are standing poses with facing flips, not full movement animations. No combat, collision between players, camera scrolling, or story saves in Link Mode.
- The host sends one packed position/facing word per available frame; the child responds via SIOMULTI. Both consoles hide the players after roughly 90 frames without a valid packet, and automatically reconnect when communication resumes.

To test, launch the same v3 ROM on both linked GBA instances, select Link Mode on both and wait for LINK ACTIVE. Use a GBA multiplayer-link capable emulator (ordinary RetroArch local controller inputs are insufficient). Link Mode does not require a save.

**Verification:** mGBA single-instance smoke tests verified startup menu, waiting room, story path with intro skip, and visual rendering of both sprites with injected test positions. Unicorn executes the compiled ARM logic in two instances with a modeled GBA SIO cable, checking connection, remote position, jump, timeout and reconnect. A real cable or linked emulator session has not yet been tested.

### v2

- 199 starting energy, 30 starting missile capacity, and doubled energy recovery from X.
- Charge Beam and Wide Beam available from the start, through a gameplay hook that preserves other beam flags.
- Press Start during the opening cinematic to advance to the normal mission briefing.

Opening gameplay, beam charging/firing, and both intro paths were smoke-tested in mGBA. Later progression and upgrade interactions are untested.

### v1

Initial proof of concept. Energy and missile capacity changes and doubled recovery. The starting beam flags were reset before gameplay, so early Charge/Wide did not work and were corrected in v2.

## Development

- `build.py` contains release-specific patch records and the local ROM/IPS builder.
- `link_mode.s` contains the ARM-state startup selector, test room, hardware serial protocol and sprite drawing.
- `link_build.py` assembles the code and includes an original bitmap font.
- `tests/test_build.py` checks record boundaries, rejects incompatible ROMs, and verifies the v2/v3 IPS release checksums.
- `tests/test_link.py` models two SIO endpoints and executes the actual compiled game loop.
- ROM offsets are zero-based. GBA ROM addresses start at 0x08000000.
- Keep generated binaries, emulator captures, ROM-derived assets, disassemblies and save files local. Commit patch source, tests and notes only.

Run tests with:

```sh
python -m unittest discover -s tests -v
```

The refactored builder was tested against the supported local input; both v2 artifacts match the previously delivered files byte for byte.
