#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

VERSION="${AIO_VERSION:-2.3.1}"
BASE="https://github.com/The412Banner/AIO-Graphics-Test/releases/download/$VERSION"
DEST="$PION_ROOT/tests"

mkdir -p "$DEST"

for name in AIO-Graphics-Test-32bit.exe AIO-Graphics-Test-64bit.exe; do
    if [ -s "$DEST/$name" ]; then
        log "cached $name"
        continue
    fi
    log "downloading $name"
    curl -fL --retry 3 --progress-bar -o "$DEST/$name" "$BASE/$name"
done

printf '32-bit: %s\n' "$DEST/AIO-Graphics-Test-32bit.exe"
printf '64-bit: %s\n' "$DEST/AIO-Graphics-Test-64bit.exe"
