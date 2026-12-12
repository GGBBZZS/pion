#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

SRC="$PION_ROOT/vendor/wine"
BUILD="$PION_ROOT/dist/wine-build"
PREFIX="$PION_ROOT/dist/wine"
ARCH="$(host_arch)"

[ -x "$SRC/configure" ] || die "Wine source is missing. Run scripts/fetch-wine.sh first."

# Optional modules link krb5 and ffmpeg from whatever prefix built them. The
# packaging step rewrites those load commands to the bundled libraries, and that
# only works when the Mach-O header has spare room for a longer path. The flag
# costs nothing at runtime and keeps the archive independent of MacPorts or
# Homebrew.
export LDFLAGS="-Wl,-headerpad_max_install_names ${LDFLAGS:-}"

# Wine loads the host Vulkan loader at runtime. Prefer the bundled copy, then
# any prefix the host provides, and add it to the linker path for configure.
if VULKAN_LIB_DIR="$(vulkan_loader_dir)"; then
    export LDFLAGS="-L$VULKAN_LIB_DIR $LDFLAGS"
    log "Vulkan loader: $VULKAN_LIB_DIR"
else
    warn "Vulkan loader not found. Run scripts/stage-runtime-deps.sh or install one first."
fi

if [ -n "${WINE_ARCHS:-}" ]; then
    ARCHS="$WINE_ARCHS"
else
    case "$ARCH" in
        x86_64) ARCHS="i386,x86_64" ;;
        arm64) ARCHS="aarch64" ;;
    esac
fi

mkdir -p "$BUILD" "$PREFIX"
cd "$BUILD"

if [ ! -f config.status ]; then
    log "configuring Wine for $ARCHS"
    "$SRC/configure" \
        --prefix="$PREFIX" \
        --enable-archs="$ARCHS" \
        --with-vulkan \
        --disable-tests
fi

log "building Wine"
make -j"$(sysctl -n hw.ncpu)"

log "installing Wine into $PREFIX"
make install

printf '\nWine installed at %s\n' "$PREFIX"
printf 'Run ./pion --status to confirm the launcher sees it.\n'
