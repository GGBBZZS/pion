#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

MOLTENVK_VERSION="${MOLTENVK_VERSION:-1.4.2}"
MOLTENVK_URL="${MOLTENVK_URL:-https://github.com/KhronosGroup/MoltenVK/releases/download/v$MOLTENVK_VERSION/MoltenVK-macos.tar}"

CACHE="$PION_ROOT/.cache"
ARCHIVE="$CACHE/MoltenVK-$MOLTENVK_VERSION-macos.tar"
EXTRACT="$CACHE/moltenvk-$MOLTENVK_VERSION"
VENDOR="$PION_ROOT/vendor/moltenvk"
RUNTIME="$PION_ROOT/runtime/common/moltenvk"

if [ -f "$VENDOR/VERSION" ] && grep -q "$MOLTENVK_VERSION" "$VENDOR/VERSION"; then
    log "MoltenVK $MOLTENVK_VERSION is already staged"
    exit 0
fi

mkdir -p "$CACHE" "$RUNTIME"

if [ ! -f "$ARCHIVE" ]; then
    log "downloading MoltenVK $MOLTENVK_VERSION"
    curl -fL --retry 3 -o "$ARCHIVE" "$MOLTENVK_URL"
else
    log "using cached archive $ARCHIVE"
fi

rm -rf "$EXTRACT"
mkdir -p "$EXTRACT"
tar -xf "$ARCHIVE" -C "$EXTRACT"

DYLIB="$EXTRACT/MoltenVK/MoltenVK/dynamic/dylib/macOS/libMoltenVK.dylib"
ICD="$EXTRACT/MoltenVK/MoltenVK/dynamic/dylib/macOS/MoltenVK_icd.json"
[ -f "$DYLIB" ] || die "libMoltenVK.dylib is missing from the archive"

rm -rf "$VENDOR"
mv "$EXTRACT/MoltenVK" "$VENDOR"
printf '%s\n' "$MOLTENVK_VERSION" > "$VENDOR/VERSION"

cp -f "$DYLIB" "$RUNTIME/libMoltenVK.dylib"
cp -f "$ICD" "$RUNTIME/MoltenVK_icd.json"

# Upstream marks MoltenVK as a portability driver. The Khronos loader then
# requires every app to enable VK_KHR_portability_enumeration, and DXVK does
# not, so instance creation fails with "Found no drivers". MoltenVK is the
# native driver on macOS, so drop the flag from the staged manifest.
perl -0pi -e 's/,\s*"is_portability_driver"\s*:\s*true//' "$RUNTIME/MoltenVK_icd.json"

printf '%s\n' "$MOLTENVK_VERSION" > "$RUNTIME/VERSION"

log "MoltenVK $MOLTENVK_VERSION staged at $RUNTIME"
lipo -info "$RUNTIME/libMoltenVK.dylib"
