#!/bin/sh
# From the checkout root, after building v4. No game data goes to the network.
set -eu
if [ "$#" -ne 0 ] && [ "$#" -ne 1 ]; then
    echo "Usage: sh tests/run_linked_v4.sh [new-private-metrics-file]" >&2
    exit 2
fi
rom=dist/Fusion-Overdrive-v4.gba
echo "5e2fd0c8b9b775c131cf68bc8ec05dbcf4fca2d1a84546092cc8d8e0cfaede4f  $rom" | sha256sum -c -
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$work/mgba
ini=$src/src/third-party/inih
mirror=https://deb.debian.org/debian/pool/main

# Debian's source archive omits the bundled INI parser.
curl -fsSL "$mirror/m/mgba/mgba_0.10.5+dfsg.orig.tar.xz" -o "$work/mgba.tar.xz"
curl -fsSL "$mirror/libi/libinih/libinih_59.orig.tar.gz" -o "$work/ini.tar.gz"
echo "8aee6705d2dd0fa1cbfdba2c2c475f630001d855b384849a1a6288e9aa376680  $work/mgba.tar.xz" | sha256sum -c -
echo "062279922805f5e9a369551a08d5ddb506140fe50774183ffdbb7c22bb97e3f4  $work/ini.tar.gz" | sha256sum -c -
mkdir -p "$ini"
tar -xJf "$work/mgba.tar.xz" -C "$src" --strip-components=1
tar -xzf "$work/ini.tar.gz" -C "$ini" --strip-components=1
cmake -S "$src" -B "$work/build" -DLIBMGBA_ONLY=ON -DM_CORE_GB=OFF -DCMAKE_BUILD_TYPE=Release
cmake --build "$work/build" --target mgba -j4
# Match the release layout of mGBA's internal structs, including NDEBUG.
cc -O2 -Wall -DNDEBUG -DM_CORE_GBA -DUSE_PTHREADS \
    -I"$src/include" -I"$work/build/include" tests/linked_v4.c \
    "$work/build/libmgba.a" -lm -pthread -o "$work/linked"
# Discard verbose internal emulator logs. Checks and results use stderr.
timeout 120 "$work/linked" "$rom" "$@" >/dev/null
