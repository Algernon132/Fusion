# Fusion Overdrive

An experimental Metroid Fusion ROM hack for the US release. This repository contains the patch-building source and development notes. Supply your own clean ROM locally. No original or patched ROMs, extracted assets, saves, or BIOS files belong in this repository.

## Build

Python 3.10+ and the standard library are sufficient. From the repository root, run:

```sh
python build.py "/path/to/your/clean.gba"
```

The builder checks the input is exactly 8 MiB and has SHA-1 `ca33f4348c2c05dd330d37b97e2c5a69531dfe87` (US game code AMTE). Other ROM revisions and already-patched ROMs are not supported.

The default release is v2. Outputs are `dist/Fusion-Overdrive-v2.gba` and `dist/Fusion-Overdrive-v2.ips`. Run the GBA file in mGBA or apply the IPS file to the supported clean ROM. Start a new save for initial equipment changes. Use `--version 1` to reproduce the initial proof of concept and `--out` to specify an alternative local output directory.

## Release history

### v2

- 199 starting energy, 30 starting missile capacity, and doubled energy recovery from X.
- Charge Beam and Wide Beam available from the start, through a gameplay hook that preserves other beam flags.
- Press Start during the opening cinematic to advance to the normal mission briefing.

Opening gameplay, beam charging/firing, and both intro paths were smoke-tested in mGBA. Later progression and upgrade interactions are untested.

### v1

Initial proof of concept. Energy and missile capacity changes and doubled recovery. The starting beam flags were reset before gameplay, so early Charge/Wide did not work and were corrected in v2.

## Development

- `build.py` contains release-specific patch records and the local ROM/IPS builder.
- `tests/test_build.py` checks record boundaries, rejects incompatible ROMs, and verifies the v2 IPS release checksum.
- ROM offsets are zero-based. GBA ROM addresses start at 0x08000000.
- Keep generated binaries, emulator captures, ROM-derived assets, disassemblies and save files local. Commit patch source, tests and notes only.

Run tests with:

```sh
python -m unittest discover -s tests -v
```

The refactored builder was tested against the supported local input; both v2 artifacts match the previously delivered files byte for byte.
