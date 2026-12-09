#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

DXVK_VERSION="${DXVK_SAREK_VERSION:-1.14.1}"
REPO_URL="${DXVK_SAREK_REPO:-https://github.com/pythonlover02/dxvk-sarek}"
RELEASE_URL="$REPO_URL/releases/download/v$DXVK_VERSION/dxvk-sarek-$DXVK_VERSION.tar.gz"

CACHE="$PION_ROOT/.cache"
ARCHIVE="$CACHE/dxvk-sarek-$DXVK_VERSION.tar.gz"
EXTRACT="$CACHE/dxvk-sarek-$DXVK_VERSION"
ARCH="$(host_arch)"
DEST="$PION_ROOT/runtime/$ARCH/dxvk-sarek"

mkdir -p "$CACHE" "$DEST"

if [ ! -f "$ARCHIVE" ]; then
    log "downloading DXVK-Sarek $DXVK_VERSION binaries"
    curl -fL --retry 3 -o "$ARCHIVE" "$RELEASE_URL"
else
    log "using cached archive $ARCHIVE"
fi

if [ -d "$EXTRACT" ]; then
    rm -rf "$EXTRACT"
fi
tar -xzf "$ARCHIVE" -C "$CACHE"

case "$ARCH" in
    x86_64)
        mkdir -p "$DEST/x64" "$DEST/x32"
        cp -f "$EXTRACT"/build/x64/*.dll "$DEST/x64/"
        cp -f "$EXTRACT"/build/x32/*.dll "$DEST/x32/"
        ;;
    arm64)
        warn "DXVK-Sarek $DXVK_VERSION ships x86_64 and i386 DLLs only"
        warn "arm64 keeps an empty runtime slot until a native build exists"
        mkdir -p "$DEST/x64" "$DEST/x32"
        ;;
esac

cp -f "$EXTRACT/LICENSE" "$DEST/LICENSE" 2>/dev/null || true
printf '%s\n' "$DXVK_VERSION" > "$DEST/VERSION"

if [ ! -d "$PION_ROOT/vendor/dxvk-sarek/.git" ]; then
    log "cloning DXVK-Sarek source for future builds"
    git clone --depth 1 --branch "v$DXVK_VERSION" \
        --recurse-submodules --shallow-submodules \
        "$REPO_URL.git" "$PION_ROOT/vendor/dxvk-sarek"
else
    log "DXVK-Sarek source is already present"
fi

log "DXVK-Sarek $DXVK_VERSION staged for $ARCH"
