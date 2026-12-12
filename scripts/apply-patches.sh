#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

WINE_DIR="${WINE_DIR:-$PION_ROOT/vendor/wine}"
ARCH="$(host_arch)"
DRY_RUN=0
REVERSE=0
LIST_ONLY=0

usage() {
    cat <<'EOF'
Usage: apply-patches.sh [--dry-run] [--reverse] [--list]

Applies every .patch file from patches/common first, then from the matching
architecture directory. Patches use -p1 and are sorted by filename, so name
them 0001-something.patch, 0002-other.patch and so on.

Options:
  --dry-run   Test each patch without changing files.
  --reverse   Undo the patches.
  --list      Only print what would be applied.
  -h, --help  Show this help.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1; shift ;;
        --reverse) REVERSE=1; shift ;;
        --list) LIST_ONLY=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1" ;;
    esac
done

[ -d "$WINE_DIR" ] || die "Wine source is missing: $WINE_DIR"

shopt -s nullglob

count=0
for dir in "$PION_ROOT/patches/common" "$PION_ROOT/patches/$ARCH"; do
    [ -d "$dir" ] || continue
    patches=("$dir"/*.patch)
    [ ${#patches[@]} -gt 0 ] || continue

    for p in "${patches[@]}"; do
        rel="${p#"$PION_ROOT"/}"
        if [ "$LIST_ONLY" = "1" ]; then
            printf '%s\n' "$rel"
            count=$((count + 1))
            continue
        fi

        if [ "$DRY_RUN" = "1" ]; then
            log "checking $rel"
            patch -p1 --batch --forward --dry-run -d "$WINE_DIR" < "$p"
        elif [ "$REVERSE" = "1" ]; then
            log "reversing $rel"
            patch -p1 --batch -R -d "$WINE_DIR" < "$p"
        else
            # --forward stops patch from undoing a change that is already in the
            # tree. Under --batch it would otherwise assume the reverse.
            log "applying $rel"
            patch -p1 --batch --forward -d "$WINE_DIR" < "$p"
        fi
        count=$((count + 1))
    done
done

if [ "$LIST_ONLY" = "1" ]; then
    printf '%s patch(es) available for %s\n' "$count" "$ARCH"
else
    printf '%s patch(es) processed for %s\n' "$count" "$ARCH"
fi
