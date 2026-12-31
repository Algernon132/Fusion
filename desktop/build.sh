#!/usr/bin/env bash
# Run on Linux. Keep generated ROM-derived code and executables in ignored paths.
set -euo pipefail
if [[ $# != 2 || ( $1 != smoke && $1 != campaign && $1 != windows ) ]]; then
    echo 'Usage: bash desktop/build.sh smoke|campaign|windows /path/to/clean.gba' >&2
    exit 2
fi
rom=$(realpath "$2")
cd "$(dirname "$0")/.."
out="$PWD/build/desktop"
mkdir -p "$out" dist
python desktop/generate.py "$rom" > "$out/patch.h.tmp"
mv "$out/patch.h.tmp" "$out/patch.h"
archive="$out/mgba.tar.gz"
if [[ ! -f "$archive" ]]; then
    curl -fsSL https://codeload.github.com/mgba-emu/mgba/tar.gz/refs/tags/0.11.0 -o "$archive.tmp"
    mv "$archive.tmp" "$archive"
fi
echo "0aa766c19087ae34ad23d85889e540c80a459f9de49ea1b76efee160bbb7aadf  $archive" | sha256sum -c -
src="$out/mgba"
mkdir -p "$src"
tar -xzf "$archive" -C "$src" --strip-components=1
lib="$out/$1"
if [[ $1 == campaign ]]; then lib="$out/smoke"; fi
opts=(-DLIBMGBA_ONLY=ON -DM_CORE_GB=OFF -DCMAKE_BUILD_TYPE=Release)
flags=(-std=c11 -O2 -Wall -DNDEBUG -DBUILD_STATIC -D_GNU_SOURCE -DM_CORE_GBA
       -DENABLE_DIRECTORIES -DENABLE_VFS -DENABLE_VFS_FD "-I$out" "-I$src/include" "-I$lib/include")
if [[ $1 == windows ]]; then
    zig=$(python -c 'import ziglang; print(ziglang.__path__[0]+"/zig")')
    for tool in cc c++ ar ranlib; do
        target=""
        if [[ $tool == c* ]]; then target="-target x86_64-windows-gnu"; fi
        printf '#!/bin/sh\nexec "%s" %s %s "$@"\n' "$zig" "$tool" "$target" > "$out/z$tool"
        chmod +x "$out/z$tool"
    done
    cat > "$out/windows.cmake" <<CMAKE
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR x86_64)
set(CMAKE_C_COMPILER "$out/zcc")
set(CMAKE_CXX_COMPILER "$out/zc++")
set(CMAKE_AR "$out/zar")
set(CMAKE_RANLIB "$out/zranlib")
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
CMAKE
    opts+=("-DCMAKE_TOOLCHAIN_FILE=$out/windows.cmake")
    # Static try-compiles cannot detect missing linker symbols on this target.
    for symbol in CRC32 FREELOCALE FUTIMENS FUTIMES LOCALTIME_R NEWLOCALE POPCOUNT32 REALPATH \
                  SNPRINTF_L STRLCPY STRNDUP STRTOF_L USELOCALE VASPRINTF; do
        opts+=("-DHAVE_$symbol=OFF")
    done
fi
cmake -S "$src" -B "$lib" "${opts[@]}"
cmake --build "$lib" --target mgba -j4
if [[ $1 == campaign ]]; then
    cc "${flags[@]}" -DUSE_PTHREADS desktop/poses.c desktop/world.c desktop/checkpoint.c desktop/campaign_test.c \
       "$lib/libmgba.a" -lm -pthread -o "$out/campaign-runner"
    "$out/campaign-runner" "$rom"
    exit
fi
if [[ $1 == smoke ]]; then
    cc "${flags[@]}" -DUSE_PTHREADS desktop/world.c desktop/fan_test.c -o "$out/fan-test"
    "$out/fan-test"
    cc "${flags[@]}" -DUSE_PTHREADS desktop/session.c desktop/poses.c desktop/world.c desktop/checkpoint.c desktop/smoke.c "$lib/libmgba.a" \
       -lm -pthread -o "$out/smoke-runner"
    "$out/smoke-runner" "$rom"
    exit
fi
"$out/zcc" "${flags[@]}" -D_FILE_OFFSET_BITS=64 desktop/session.c desktop/poses.c desktop/world.c desktop/checkpoint.c desktop/windows.c \
    "$lib/libmgba.a" -lws2_32 -lshlwapi -luser32 -lgdi32 -lcomdlg32 -lwinmm \
    -lxinput9_1_0 -lshell32 -lole32 -Wl,--subsystem,windows -s -o dist/Fusion-Overdrive.exe
python desktop/package.py "$src"
