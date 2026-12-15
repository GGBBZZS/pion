#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

SRC="$PION_ROOT/vendor/fex"
BUILD="$PION_ROOT/dist/fex-build"
OUT="$PION_ROOT/runtime/arm64/fex"
REV="$(fex_pin_revision)"
VERSION="$(fex_pin_version)"

usage() {
    cat <<'EOF'
Usage: scripts/build-fex.sh

Builds FEX's two Wine emulator DLLs with llvm-mingw and installs them into
runtime/arm64/fex:

  libarm64ecfex.dll  x86_64 Windows programs, loaded as the ARM64EC emulator
  libwow64fex.dll    32-bit x86 Windows programs, loaded through WoW64

The DLLs are Windows PE files, so they can be cross-built on any Mac. The
arm64 Wine that loads them has to be built on an arm64 host.

Run scripts/fetch-fex.sh first. The expected compilers are the ones from
llvm-mingw: arm64ec-w64-mingw32-clang and aarch64-w64-mingw32-clang.
EOF
}

case "${1:-}" in
    -h|--help) usage; exit 0 ;;
esac

[ -d "$SRC/Source" ] || die "FEX source is missing. Run scripts/fetch-fex.sh first."

for tool in cmake ninja arm64ec-w64-mingw32-clang aarch64-w64-mingw32-clang; do
    command -v "$tool" >/dev/null 2>&1 ||
        die "$tool is missing. Install cmake and ninja, and put llvm-mingw on PATH."
done

JOBS="$(sysctl -n hw.ncpu)"

build_one() {
    local triple="$1"
    local target="$2"
    local dir="$BUILD/$target"

    log "building $target with $triple"
    cmake -G Ninja -S "$SRC" -B "$dir" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_TOOLCHAIN_FILE="$SRC/Data/CMake/toolchain_mingw.cmake" \
        -DMINGW_TRIPLE="$triple" \
        -DCMAKE_INSTALL_LIBDIR="lib/wine/aarch64-windows" \
        -DBUILD_TESTING=False \
        -DENABLE_LTO=False \
        -DENABLE_ASSERTIONS=False \
        -DENABLE_JEMALLOC_GLIBC_ALLOC=False \
        -DTUNE_ARCH=generic \
        -DTUNE_CPU=none \
        -DRANGES_NATIVE=False \
        -DOVERRIDE_VERSION="FEX-$VERSION" \
        -DOVERRIDE_HASH="$REV"

    ninja -C "$dir" -j"$JOBS" "$target"

    [ -f "$dir/Bin/lib$target.dll" ] || die "the build did not produce lib$target.dll"
    cp -f "$dir/Bin/lib$target.dll" "$OUT/"
}

mkdir -p "$OUT"

build_one arm64ec-w64-mingw32 arm64ecfex
build_one aarch64-w64-mingw32 wow64fex

cp -f "$SRC/LICENSE" "$OUT/LICENSE"
printf '%s\n' "$VERSION" > "$OUT/VERSION"
printf '%s\n' "${REV:0:8}" > "$OUT/REVISION"

log "FEX installed at $OUT"
printf '  %s\n' "$OUT/libarm64ecfex.dll" "$OUT/libwow64fex.dll"
