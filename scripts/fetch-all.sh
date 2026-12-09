#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

"$PION_ROOT/scripts/fetch-wine.sh"
"$PION_ROOT/scripts/fetch-dxvk-sarek.sh"
"$PION_ROOT/scripts/fetch-dxmt.sh"
"$PION_ROOT/scripts/fetch-moltenvk.sh"

printf '\nAll sources are in place.\n'
printf 'Next, run scripts/stage-runtime-deps.sh to bundle the Vulkan loader and FreeType.\n'
