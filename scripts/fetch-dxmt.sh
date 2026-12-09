#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

DXMT_VERSION="${DXMT_VERSION:-0.81}"
REPO_URL="${DXMT_REPO:-https://github.com/3Shain/dxmt}"
RELEASE_URL="$REPO_URL/releases/download/v$DXMT_VERSION/dxmt-v$DXMT_VERSION.tar.gz"

CACHE="$PION_ROOT/.cache"
ARCHIVE="$CACHE/dxmt-v$DXMT_VERSION.tar.gz"
EXTRACT="$CACHE/dxmt-v$DXMT_VERSION"

mkdir -p "$CACHE"

if [ ! -f "$ARCHIVE" ]; then
    log "downloading DXMT $DXMT_VERSION"
    curl -fL --retry 3 -o "$ARCHIVE" "$RELEASE_URL"
else
    log "using cached archive $ARCHIVE"
fi

rm -rf "$EXTRACT"
mkdir -p "$EXTRACT"
tar -xzf "$ARCHIVE" -C "$EXTRACT"

SRC="$EXTRACT/v$DXMT_VERSION"
[ -d "$SRC" ] || SRC="$EXTRACT/dxmt-v$DXMT_VERSION"
[ -d "$SRC" ] || die "unexpected DXMT archive layout in $ARCHIVE"

# DXMT ships Windows PEs for both architectures and a unix winemetal.so.
# The PE side goes into the prefix, the unix side goes next to Wine's own
# unix libraries when the mode is selected.
stage_arch() {
    local arch="$1" win_dir="$2" unix_dir="$3"
    local dest="$PION_ROOT/runtime/$arch/dxmt"
    local dll

    [ -d "$SRC/$win_dir" ] || die "DXMT archive has no $win_dir directory"
    [ -f "$SRC/$unix_dir/winemetal.so" ] || die "DXMT archive has no $unix_dir/winemetal.so"

    mkdir -p "$dest/x64" "$dest/unix"

    for dll in d3d10core.dll d3d11.dll dxgi.dll winemetal.dll; do
        [ -f "$SRC/$win_dir/$dll" ] || die "DXMT archive has no $win_dir/$dll"
        cp -f "$SRC/$win_dir/$dll" "$dest/x64/"
    done

    cp -f "$SRC/$unix_dir/winemetal.so" "$dest/unix/"
    printf '%s\n' "$DXMT_VERSION" > "$dest/VERSION"
}

stage_arch x86_64 x86_64-windows x86_64-unix
stage_arch arm64 aarch64-windows aarch64-unix

# Keep the license with the binaries so a bundle can carry the notice.
if curl -fL --retry 3 -o "$PION_ROOT/runtime/x86_64/dxmt/LICENSE" \
    "$REPO_URL/raw/v$DXMT_VERSION/LICENSE"; then
    cp -f "$PION_ROOT/runtime/x86_64/dxmt/LICENSE" "$PION_ROOT/runtime/arm64/dxmt/LICENSE"
else
    warn "could not download the DXMT license text"
    rm -f "$PION_ROOT/runtime/x86_64/dxmt/LICENSE"
fi

printf 'DXMT %s\n' "$DXMT_VERSION"
printf 'License: LGPL-2.1, see https://github.com/3Shain/dxmt\n'
printf 'DXMT needs Metal 3, macOS 14 or newer, and a 64-bit game.\n'
log "DXMT $DXMT_VERSION staged for x86_64 and arm64"
