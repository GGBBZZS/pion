#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

usage() {
    cat <<'EOF'
Usage: scripts/package-release.sh [options]

Builds a relocatable Píon archive for one host architecture. The archive
contains the launcher, the Wine install, the staged runtime libraries and the
documentation. It does not contain vendor sources or the build directory.

Options:
  --arch ARCH       x86_64 or arm64. Defaults to the host architecture.
  --version TEXT    Version used in the archive name. Defaults to git describe.
  --output DIR      Directory for the archive. Defaults to dist/release.
  --keep-stage      Keep the unpacked staging tree next to the archive.
  -h, --help        Show this help.

The Wine tree must already be built with make build-wine, and the runtime
libraries for the selected architecture must already be staged with
make stage-deps. Run stage-deps again after building Wine so optional module
libraries are included in the archive.
EOF
}

ARCH="$(host_arch)"
VERSION=""
OUT="$PION_ROOT/dist/release"
KEEP_STAGE=0

while [ $# -gt 0 ]; do
    case "$1" in
        --arch)
            [ $# -ge 2 ] || die "--arch needs a value"
            ARCH="$2"
            shift 2
            ;;
        --version)
            [ $# -ge 2 ] || die "--version needs a value"
            VERSION="$2"
            shift 2
            ;;
        --output)
            [ $# -ge 2 ] || die "--output needs a value"
            OUT="$2"
            shift 2
            ;;
        --keep-stage)
            KEEP_STAGE=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "unknown option: $1"
            ;;
    esac
done

case "$ARCH" in
    x86_64|arm64) ;;
    *) die "architecture must be x86_64 or arm64, got: $ARCH" ;;
esac

if [ -z "$VERSION" ]; then
    VERSION="$(git -C "$PION_ROOT" describe --tags --always --dirty 2>/dev/null || printf 'dev')"
fi
SAFE_VERSION="$(printf '%s' "$VERSION" | sed 's/[^A-Za-z0-9._-]/_/g')"
[ -n "$SAFE_VERSION" ] || SAFE_VERSION="dev"

WINE="$PION_ROOT/dist/wine/bin/wine"
[ -x "$WINE" ] || die "Wine is not built at $WINE. Run make build-wine first."

WINE_FILE="$(file -b "$WINE" 2>/dev/null || true)"
case "$ARCH" in
    x86_64) printf '%s\n' "$WINE_FILE" | grep -q 'x86_64' || die "$WINE is not an x86_64 binary" ;;
    arm64)  printf '%s\n' "$WINE_FILE" | grep -q 'arm64'  || die "$WINE is not an arm64 binary" ;;
esac

LIBS="$PION_ROOT/runtime/common/lib/$ARCH"
[ -f "$LIBS/libvulkan.1.dylib" ] || die "runtime libraries for $ARCH are missing. Run make stage-deps first."
[ -f "$PION_ROOT/dist/wine/bin/wineserver" ] || die "the Wine install is incomplete: wineserver is missing"

if [ ! -f "$PION_ROOT/runtime/$ARCH/dxvk-sarek/VERSION" ]; then
    warn "DXVK-Sarek is not staged for $ARCH; D3D10 and D3D11 will need DXMT or WineD3D"
fi
if [ ! -f "$PION_ROOT/runtime/$ARCH/dxmt/VERSION" ]; then
    warn "DXMT is not staged for $ARCH"
fi
if [ "$ARCH" = "arm64" ] && ! fex_supported; then
    die "FEX is not staged. Run make build-fex before packaging the arm64 archive."
fi

NAME="pion-$SAFE_VERSION-$ARCH"
STAGE="$OUT/$NAME"

rm -rf "$STAGE"
mkdir -p "$STAGE"
log "staging $NAME in $STAGE"

copy_item() {
    local src="$1" dest="$2"
    [ -e "$src" ] || return 0
    ditto "$src" "$dest"
}

for item in pion LICENSE README.md THIRD_PARTY.md Makefile configure.sh scripts docs patches files; do
    copy_item "$PION_ROOT/$item" "$STAGE/$item"
done

mkdir -p "$STAGE/tests"
for item in README.md smoke-hello.c; do
    [ -f "$PION_ROOT/tests/$item" ] && cp "$PION_ROOT/tests/$item" "$STAGE/tests/$item"
done

# Keep the source version marker so --status can name the Wine tree. The full
# vendor source is not part of a runtime archive.
mkdir -p "$STAGE/vendor/wine"
[ -f "$PION_ROOT/vendor/wine/VERSION" ] && cp "$PION_ROOT/vendor/wine/VERSION" "$STAGE/vendor/wine/VERSION"

# Only the runtime set for this architecture is shipped. A process cannot load
# dylibs built for the other CPU, and the unused set only makes the archive big.
mkdir -p "$STAGE/runtime/common/lib"
copy_item "$PION_ROOT/runtime/common/README.md" "$STAGE/runtime/common/README.md"
copy_item "$PION_ROOT/runtime/common/moltenvk" "$STAGE/runtime/common/moltenvk"
copy_item "$LIBS" "$STAGE/runtime/common/lib/$ARCH"
copy_item "$PION_ROOT/runtime/$ARCH" "$STAGE/runtime/$ARCH"

mkdir -p "$STAGE/dist"
ditto "$PION_ROOT/dist/wine" "$STAGE/dist/wine"

# Build headers and man pages are not used at runtime.
rm -rf "$STAGE/dist/wine/include" "$STAGE/dist/wine/share/man"

find "$STAGE" -name '.DS_Store' -delete
find "$STAGE" -name '__pycache__' -type d -prune -exec rm -rf {} + 2>/dev/null || true
find "$STAGE" -name '*.pyc' -delete

# Wine's optional modules link the host's krb5 and ffmpeg libraries by absolute
# path. The staged copies live inside the archive, so add an LC_RPATH that points
# at the bundled directory and rewrite those load commands to @rpath. A longer
# path only fits when Wine was linked with -headerpad_max_install_names, so the
# rewrite is skipped when the rpath cannot be added. Those modules still work
# through the launcher, which puts the same directory on
# DYLD_FALLBACK_LIBRARY_PATH, and the check below reports what is left.
BUNDLED_RPATH="@loader_path/../../../../../runtime/common/lib/$ARCH"
external_deps() {
    local so="$1"
    otool -L "$so" 2>/dev/null | tail -n +2 | awk '{print $1}' |
        grep -E '^(/opt/local|/usr/local|/opt/homebrew)/' || true
}

rewrite_wine_module() {
    local so="$1" dep name
    [ -n "$(external_deps "$so")" ] || return 0

    if ! otool -l "$so" 2>/dev/null | grep -q "path $BUNDLED_RPATH "; then
        install_name_tool -add_rpath "$BUNDLED_RPATH" "$so" 2>/dev/null || true
    fi
    if ! otool -l "$so" 2>/dev/null | grep -q "path $BUNDLED_RPATH "; then
        return 0
    fi

    while IFS= read -r dep; do
        [ -n "$dep" ] || continue
        name="$(basename "$dep")"
        if [ -f "$STAGE/runtime/common/lib/$ARCH/$name" ]; then
            install_name_tool -change "$dep" "@rpath/$name" "$so" 2>/dev/null || true
        fi
    done < <(external_deps "$so")
    codesign --force --sign - --timestamp=none "$so" >/dev/null 2>&1 || true
}

while IFS= read -r so; do
    rewrite_wine_module "$so"
done < <(find "$STAGE/dist/wine" -name '*.so' -type f)

leftovers=0
while IFS= read -r so; do
    while IFS= read -r dep; do
        [ -n "$dep" ] || continue
        if [ -f "$STAGE/runtime/common/lib/$ARCH/$(basename "$dep")" ]; then
            log "$(basename "$so") keeps $dep, resolved through DYLD_FALLBACK_LIBRARY_PATH"
        else
            warn "$(basename "$so") still needs $dep, which is not bundled"
            leftovers=$((leftovers + 1))
        fi
    done < <(external_deps "$so")
done < <(find "$STAGE/dist/wine" -name '*.so' -type f)
[ "$leftovers" = "0" ] || warn "$leftovers dependency path(s) point outside the archive and are not bundled"

{
    printf 'Píon pre-release\n'
    printf 'version: %s\n' "$VERSION"
    printf 'commit: %s\n' "$(git -C "$PION_ROOT" rev-parse --short HEAD 2>/dev/null || printf unknown)"
    printf 'arch: %s\n' "$ARCH"
    printf 'built: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf 'macOS: %s (%s)\n' "$(sw_vers -productVersion 2>/dev/null || printf unknown)" "$(sw_vers -buildVersion 2>/dev/null || printf unknown)"
    printf 'wine: %s\n' "$(cat "$PION_ROOT/vendor/wine/VERSION" 2>/dev/null || printf unknown)"
    printf 'dxvk-sarek: %s\n' "$(cat "$PION_ROOT/runtime/$ARCH/dxvk-sarek/VERSION" 2>/dev/null || printf 'not staged')"
    printf 'dxmt: %s\n' "$(cat "$PION_ROOT/runtime/$ARCH/dxmt/VERSION" 2>/dev/null || printf 'not staged')"
    if [ "$ARCH" = "arm64" ]; then
        printf 'fex: %s\n' "$(cat "$PION_ROOT/runtime/arm64/fex/VERSION" 2>/dev/null || printf 'not staged')"
    fi
    printf 'moltenvk: %s\n' "$(cat "$PION_ROOT/runtime/common/moltenvk/VERSION" 2>/dev/null || printf unknown)"
    printf 'runtime libs: %s\n' "$(find "$STAGE/runtime/common/lib/$ARCH" -maxdepth 1 -type f -name '*.dylib' | wc -l | tr -d ' ')"
    printf '\nRun:\n'
    printf '  cd %s\n' "$NAME"
    printf '  ./pion --status\n'
    if [ "$ARCH" = "arm64" ]; then
        printf '  ./pion /path/to/Game.exe\n'
    else
        printf '  DXVK_SK_ON=1 ./pion /path/to/Game.exe\n'
    fi
} > "$STAGE/BUILD-INFO.txt"

if [ "$ARCH" = "x86_64" ]; then
    cat > "$STAGE/RELEASE-NOTES.txt" <<'EOF'
This archive is the x86_64 Píon build. It runs on Intel Macs and on Apple
Silicon through Rosetta 2. Use it for x86 and x86_64 Windows programs, which is
most Windows games.

The arm64 archive runs the same programs natively on Apple Silicon, with FEX
translating the x86 code, and no Rosetta.

Read docs/testing.md before testing a title that is known to hang or panic the
GPU driver. Megabonk is unsafe on Intel UHD 770 hardware.
EOF
else
    cat > "$STAGE/RELEASE-NOTES.txt" <<'EOF'
This archive is the native arm64 Píon build for Apple Silicon. Wine runs as
arm64 code and FEX translates x86_64 and 32-bit x86 Windows programs, so this
archive runs most Windows games without Rosetta.

DXMT is the default renderer and draws Direct3D 10 and 11 on Metal. WineD3D
handles Direct3D 9 and below. DXVK-Sarek is not built for arm64.

macOS only grants the low 4 GB address space and 4K pages to a process with the
cross-architecture entitlement. Until this build is signed with a provisioning
profile that authorizes it, the loader has to be allowlisted once per Mac and
again after each reboot. docs/arm64.md has the steps. Without them Wine exits
with status 137 before it reaches the game.

Read docs/testing.md before testing a title that is known to hang or panic the
GPU driver.
EOF
fi

chmod +x "$STAGE/pion"

mkdir -p "$OUT"
ARCHIVE="$OUT/$NAME.tar.gz"
rm -f "$ARCHIVE" "$ARCHIVE.sha256"
log "creating $ARCHIVE"
( cd "$OUT" && COPYFILE_DISABLE=1 tar --no-mac-metadata -czf "$NAME.tar.gz" "$NAME" )
( cd "$OUT" && shasum -a 256 "$NAME.tar.gz" > "$NAME.tar.gz.sha256" )

if [ "$KEEP_STAGE" = "0" ]; then
    rm -rf "$STAGE"
fi

log "archive ready"
printf '  %s\n' "$ARCHIVE"
printf '  %s\n' "$ARCHIVE.sha256"
printf '  %s\n' "$(du -sh "$ARCHIVE" | cut -f1)"
