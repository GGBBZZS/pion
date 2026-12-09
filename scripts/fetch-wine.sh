#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

WINE_VERSION="${WINE_VERSION:-12.0-rc1}"
WINE_SERIES="${WINE_SERIES:-12.0}"
WINE_URL="${WINE_URL:-https://dl.winehq.org/wine/source/$WINE_SERIES/wine-$WINE_VERSION.tar.xz}"

DEST="$PION_ROOT/vendor/wine"
CACHE="$PION_ROOT/.cache"
ARCHIVE="$CACHE/wine-$WINE_VERSION.tar.xz"

if [ -f "$DEST/VERSION" ] && grep -q "$WINE_VERSION" "$DEST/VERSION"; then
    log "Wine $WINE_VERSION is already staged"
    exit 0
fi

mkdir -p "$CACHE" "$PION_ROOT/vendor"

if [ ! -f "$ARCHIVE" ]; then
    log "downloading Wine $WINE_VERSION"
    curl -fL --retry 3 -o "$ARCHIVE" "$WINE_URL"
else
    log "using cached archive $ARCHIVE"
fi

log "extracting Wine $WINE_VERSION"
rm -rf "$DEST"
mkdir -p "$DEST"
tar -xf "$ARCHIVE" -C "$DEST" --strip-components=1

if [ ! -f "$DEST/VERSION" ]; then
    die "Wine extraction looks wrong, VERSION is missing"
fi

log "Wine $WINE_VERSION staged at $DEST"
