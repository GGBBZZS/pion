#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

SRC="$PION_ROOT/vendor/wine"
BUILD="$PION_ROOT/dist/wine-build"
PREFIX="$PION_ROOT/dist/wine"
ARCH="$(host_arch)"

[ -x "$SRC/configure" ] || die "Wine source is missing. Run scripts/fetch-wine.sh first."

# Optional modules link krb5 and ffmpeg from whatever prefix built them. The
# packaging step rewrites those load commands to the bundled libraries, and that
# only works when the Mach-O header has spare room for a longer path. The flag
# costs nothing at runtime and keeps the archive independent of MacPorts or
# Homebrew.
export LDFLAGS="-Wl,-headerpad_max_install_names ${LDFLAGS:-}"

# Wine loads the host Vulkan loader at runtime. Prefer the bundled copy, then
# any prefix the host provides, and add it to the linker path for configure.
if VULKAN_LIB_DIR="$(vulkan_loader_dir)"; then
    export LDFLAGS="-L$VULKAN_LIB_DIR $LDFLAGS"
    log "Vulkan loader: $VULKAN_LIB_DIR"
else
    warn "Vulkan loader not found. Run scripts/stage-runtime-deps.sh or install one first."
fi

if [ -n "${WINE_ARCHS:-}" ]; then
    ARCHS="$WINE_ARCHS"
else
    case "$ARCH" in
        x86_64) ARCHS="i386,x86_64" ;;
        # arm64ec is the emulation-compatible AArch64 target: Wine's own code
        # runs natively, and FEX translates only the program's x86_64 code.
        # i386 keeps 32-bit programs working through WoW64. Wine adds x86_64 to
        # the PE set automatically because arm64ec needs it.
        arm64) ARCHS="aarch64,arm64ec,i386" ;;
    esac
fi

if [ "$ARCH" = "arm64" ] && ! fex_supported; then
    warn "FEX is not built. An arm64 Wine without FEX runs arm64 Windows programs only."
    warn "Run make build-fex before packaging the arm64 archive."
fi

if [ "$ARCH" = "arm64" ] && [ -z "${PROVISIONING_PROFILE:-}" ]; then
    warn "No PROVISIONING_PROFILE set. The arm64 loader is ad-hoc signed and needs"
    warn "the cross-architecture entitlement allowlisted on each Mac that runs it."
    warn "See docs/arm64.md for the signed alternatives."
fi

mkdir -p "$BUILD" "$PREFIX"
cd "$BUILD"

# The architecture list and the signing inputs are baked into config.status.
# Reusing a build directory configured for another set produces a half-installed
# Wine, so start over. A changed signing input only needs configure to run again,
# which keeps the object files.
ARCHS_FILE="$BUILD/.pion-archs"
SIGN_FILE="$BUILD/.pion-signing"
SIGN_KEY="id=${CODESIGN_IDENTITY:-}|profile=${PROVISIONING_PROFILE:-}|ent=${PION_ENTITLEMENTS_FILE:-}"
RECONFIGURE=0

# Build directories made before the architecture marker existed still carry the
# configure arguments, so reuse them rather than rebuilding for no reason.
if [ -f config.status ] && [ ! -f "$ARCHS_FILE" ]; then
    previous_archs="$(./config.status --config 2>/dev/null | tr ' ' '\n' |
        sed -n 's/^--enable-archs=//p' | head -1)"
    [ -n "$previous_archs" ] && printf '%s\n' "$previous_archs" > "$ARCHS_FILE"
fi

if [ -f config.status ] && [ "$(cat "$ARCHS_FILE" 2>/dev/null || true)" != "$ARCHS" ]; then
    log "architecture set changed to $ARCHS, starting a fresh build directory"
    cd "$PION_ROOT"
    rm -rf "$BUILD"
    mkdir -p "$BUILD"
    cd "$BUILD"
fi

if [ ! -f config.status ]; then
    RECONFIGURE=1
elif [ "$(cat "$SIGN_FILE" 2>/dev/null || true)" != "$SIGN_KEY" ]; then
    log "signing inputs changed, reconfiguring"
    RECONFIGURE=1
fi

if [ "$RECONFIGURE" = "1" ]; then
    log "configuring Wine for $ARCHS"
    "$SRC/configure" \
        --prefix="$PREFIX" \
        --enable-archs="$ARCHS" \
        --with-vulkan \
        --disable-tests
    printf '%s\n' "$ARCHS" > "$ARCHS_FILE"
    printf '%s\n' "$SIGN_KEY" > "$SIGN_FILE"
fi

log "building Wine"
make -j"$(sysctl -n hw.ncpu)"

log "installing Wine into $PREFIX"
make install

# Wine signs the loader with the entitlements plist in its own source tree,
# which names the paid-account capability. A custom plist lets a free Apple
# Development profile use the -unmanaged key instead. Wine also has no notion of
# a provisioning profile, so embed one when the caller supplies it and sign the
# bundle again with the entitlements that profile authorizes.
if [ "$ARCH" = "arm64" ] &&
   { [ -n "${PION_ENTITLEMENTS_FILE:-}" ] || [ -n "${PROVISIONING_PROFILE:-}" ]; }; then
    bundle="$PREFIX/lib/wine/aarch64-unix/wine.app"
    entitlements="${PION_ENTITLEMENTS_FILE:-$SRC/loader/wine_arm64_entitlements.plist}"
    [ -d "$bundle" ] || die "wine.app is missing at $bundle"
    [ -n "${CODESIGN_IDENTITY:-}" ] ||
        die "Custom signing needs CODESIGN_IDENTITY to sign the loader"
    [ -f "$entitlements" ] || die "entitlements file not found: $entitlements"
    if [ -n "${PROVISIONING_PROFILE:-}" ]; then
        [ -f "$PROVISIONING_PROFILE" ] ||
            die "provisioning profile not found: $PROVISIONING_PROFILE"
        log "embedding $(basename "$PROVISIONING_PROFILE")"
        cp "$PROVISIONING_PROFILE" "$bundle/Contents/embedded.provisionprofile"
    fi
    log "signing the loader with $entitlements"
    codesign --force --sign "$CODESIGN_IDENTITY" \
        --entitlements "$entitlements" \
        --generate-entitlement-der "$bundle"
fi

printf '\nWine installed at %s\n' "$PREFIX"
printf 'Run ./pion --status to confirm the launcher sees it.\n'
