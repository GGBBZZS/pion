#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

REV="$(fex_pin_revision)"
DEST="$PION_ROOT/vendor/fex"
MARKER="$DEST/.pion-fex-rev"

# The FEX build needs these submodules. The test binaries and the AArch32
# decoder are not used by the Wine emulator modules and add hundreds of MB.
SUBMODULES="
External/Vulkan-Headers
External/drm-headers
External/fmt
External/range-v3
External/rpmalloc
External/unordered_dense
External/vixl
External/xxhash
Source/Common/cpp-optparse
"

if [ -f "$MARKER" ] && [ "$(cat "$MARKER")" = "$REV" ]; then
    log "FEX ${REV:0:8} is already staged"
    exit 0
fi

log "fetching FEX ${REV:0:8}"
rm -rf "$DEST"
mkdir -p "$DEST"

git -C "$DEST" init -q
git -C "$DEST" remote add origin https://github.com/FEX-Emu/FEX.git
git -C "$DEST" fetch -q --depth 1 origin "$REV"
git -C "$DEST" checkout -q FETCH_HEAD

# shellcheck disable=SC2086
git -C "$DEST" submodule update -q --init --depth 1 $SUBMODULES

# The build reads nothing from git, but the marker keeps a later run from
# re-downloading the same tree.
printf '%s\n' "$REV" > "$MARKER"

log "FEX ${REV:0:8} staged at $DEST"
