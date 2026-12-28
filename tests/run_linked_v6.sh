#!/bin/sh
# From the checkout root. Only public mGBA source is downloaded.
set -eu
case "${1:-6}" in
    6) rom=dist/Fusion-Overdrive-v6.gba; mode=-UCOOP_V7 ;;
    7) rom=dist/Fusion-Overdrive-v7.gba; mode=-DCOOP_V7 ;;
    8) rom=dist/Fusion-Overdrive-v8.gba; mode=-DCOOP_V8 ;;
    9) rom=dist/Fusion-Overdrive-v9.gba; mode=-DCOOP_V9 ;;
    10) rom=dist/Fusion-Overdrive-v10.gba; mode=-DCOOP_V10 ;;
    12) rom=dist/Fusion-Overdrive-v12.gba; mode=-DCOOP_V12 ;;
    11) rom=dist/Fusion-Overdrive-v11.gba; mode=-DCOOP_V11 ;;
    13) rom=dist/Fusion-Overdrive-v13.gba; mode=-DCOOP_V13 ;;
    *) echo 'Usage: sh tests/run_linked_v6.sh [6|7|8|9|10|11|12|13]' >&2; exit 2 ;;
esac
stress=
if [ "${2:-}" = stress ]; then
    case "$1" in
        8|11) monitor=tests/stress_v$1.py ;;
        *) echo "stress requires v8 or v11" >&2; exit 2 ;;
    esac
    shift 2
    stress=-DCOOP_STRESS
elif [ "$#" -gt 1 ]; then
    echo 'Usage: sh tests/run_linked_v6.sh [8|11] stress [options]' >&2
    exit 2
fi
test -r "$rom"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$work/mgba
mkdir "$src"
curl -fsSL https://codeload.github.com/mgba-emu/mgba/tar.gz/refs/tags/0.11.0 -o "$work/mgba.tar.gz"
echo "0aa766c19087ae34ad23d85889e540c80a459f9de49ea1b76efee160bbb7aadf  $work/mgba.tar.gz" | sha256sum -c - >&2
tar -xzf "$work/mgba.tar.gz" -C "$src" --strip-components=1
cmake -S "$src" -B "$work/build" -DLIBMGBA_ONLY=ON -DM_CORE_GB=OFF -DCMAKE_BUILD_TYPE=Release >&2
cmake --build "$work/build" --target mgba -j4 >&2
cc $stress "$mode" -O2 -Wall -DNDEBUG -DM_CORE_GBA -DUSE_PTHREADS -DENABLE_DIRECTORIES -DENABLE_VFS -DENABLE_VFS_FD \
    -I"$src/include" -I"$work/build/include" tests/linked_v6.c \
    "$work/build/libmgba.a" -lm -pthread -o "$work/linked"
if [ -n "$stress" ]; then
    python "$monitor" "$work/linked" "$rom" "$@"
    exit 0
fi
# Vary guest phase before attaching. Never park an awake core at VBlank.
for offset in 0 16 42 60 80 105 120 145 175 210 240 265 288; do
    timeout 120 "$work/linked" "$rom" "$offset" -1 >/dev/null
done
for late in 0 1; do
    timeout 120 "$work/linked" "$rom" 0 "$late" >/dev/null
done
