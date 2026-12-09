#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

usage() {
    cat <<'EOF'
Usage: graphics-select.sh <wined3d|dxvk-sarek|dxmt|status> [--prefix PATH]

Changes the DLLs in an existing Wine prefix. The Píon launcher does the
same thing automatically before it starts a program.

Options:
  --prefix PATH   Wine prefix. Defaults to WINEPREFIX, PION_PREFIX or
                  ~/Library/Application Support/pion/prefix
  -h, --help      Show this help.
EOF
}

prefix="${WINEPREFIX:-${PION_PREFIX:-$(default_prefix)}}"
mode=""

while [ $# -gt 0 ]; do
    case "$1" in
        --prefix)
            [ $# -ge 2 ] || die "--prefix needs a value"
            prefix="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            die "unknown option: $1"
            ;;
        *)
            [ -z "$mode" ] || die "only one mode can be given"
            mode="$1"
            shift
            ;;
    esac
done

[ -n "$mode" ] || { usage >&2; exit 1; }

case "$mode" in
    status)
        printf 'prefix:   %s\n' "$prefix"
        if [ -f "$prefix/.pion/graphics-mode" ]; then
            printf 'graphics: %s\n' "$(cat "$prefix/.pion/graphics-mode")"
        else
            printf 'graphics: not configured yet\n'
        fi
        if [ -f "$prefix/.pion/dxvk-files" ]; then
            printf 'dxvk dlls: %s installed\n' "$(wc -l < "$prefix/.pion/dxvk-files" | tr -d ' ')"
        else
            printf 'dxvk dlls: none installed\n'
        fi
        if [ -f "$prefix/.pion/dxmt-files" ]; then
            printf 'dxmt dlls: %s installed\n' "$(wc -l < "$prefix/.pion/dxmt-files" | tr -d ' ')"
        else
            printf 'dxmt dlls: none installed\n'
        fi
        ;;
    wined3d|dxvk-sarek|dxmt)
        prefix_is_ready "$prefix" || die "prefix is not initialized: $prefix"
        apply_graphics_mode "$mode" "$prefix"
        printf 'graphics mode: %s\n' "$mode"
        printf 'export WINEDLLOVERRIDES="%s"\n' "$GRAPHICS_DLL_OVERRIDES"
        ;;
    *)
        usage >&2
        exit 1
        ;;
esac
