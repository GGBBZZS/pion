#!/usr/bin/env bash
set -uo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
source "$PION_ROOT/scripts/common.sh"

missing_required=0
missing_optional=0

check_required() {
    local name="$1" path
    if path="$(command -v "$name" 2>/dev/null)"; then
        printf '  ok        %-18s %s\n' "$name" "$path"
    else
        printf '  missing   %-18s required\n' "$name"
        missing_required=$((missing_required + 1))
    fi
}

check_optional() {
    local name="$1" note="$2" path
    if path="$(command -v "$name" 2>/dev/null)"; then
        printf '  ok        %-18s %s\n' "$name" "$path"
    else
        printf '  optional  %-18s %s\n' "$name" "$note"
        missing_optional=$((missing_optional + 1))
    fi
}

printf 'Host\n'
printf '  macOS     %s\n' "$(sw_vers -productVersion 2>/dev/null || printf unknown)"
printf '  arch      %s\n' "$(uname -m)"
printf '  target    %s\n' "$(host_arch)"

if xcode-select -p >/dev/null 2>&1; then
    printf '  xcode     %s\n' "$(xcode-select -p)"
else
    printf '  xcode     missing, install the Command Line Tools\n'
    missing_required=$((missing_required + 1))
fi

printf '\nBuild tools\n'
check_required clang
check_required make
check_required bison
check_required flex
check_required pkg-config
check_required python3
check_required git
check_required curl
check_required patch
check_optional meson "needed to build DXVK-Sarek"
check_optional ninja "needed to build DXVK-Sarek"
check_optional cmake "needed for some subprojects"
check_optional i686-w64-mingw32-gcc "needed to build 32-bit PE modules for WoW64"
check_optional glslangValidator "useful for shader debugging"

if [ "$(host_arch)" = "arm64" ]; then
    check_required arm64ec-w64-mingw32-clang
    check_required cmake
    check_required ninja
fi

printf '\nStaged pieces\n'
if [ -f "$PION_ROOT/vendor/wine/VERSION" ]; then
    printf '  ok        wine source        %s\n' "$(cat "$PION_ROOT/vendor/wine/VERSION")"
else
    printf '  missing   wine source        run make fetch-wine\n'
    missing_required=$((missing_required + 1))
fi

DXVK="$PION_ROOT/runtime/$(host_arch)/dxvk-sarek"
if [ -f "$DXVK/VERSION" ]; then
    printf '  ok        dxvk-sarek         %s\n' "$(cat "$DXVK/VERSION")"
elif [ "$(host_arch)" = "arm64" ]; then
    printf '  optional  dxvk-sarek         not built for arm64, DXMT is the default\n'
else
    printf '  missing   dxvk-sarek         run make fetch-dxvk-sarek\n'
    missing_required=$((missing_required + 1))
fi

if [ "$(host_arch)" = "arm64" ]; then
    if fex_supported; then
        printf '  ok        fex                %s (%s)\n' "$(fex_version)" "$(fex_staged_revision)"
    else
        printf '  missing   fex                run make build-fex\n'
        missing_required=$((missing_required + 1))
    fi
fi

if [ -f "$PION_ROOT/runtime/common/moltenvk/libMoltenVK.dylib" ]; then
    printf '  ok        moltenvk           %s\n' "$(cat "$PION_ROOT/runtime/common/moltenvk/VERSION")"
else
    printf '  missing   moltenvk           run make fetch-moltenvk\n'
    missing_required=$((missing_required + 1))
fi

RUNTIME_LIBS="$(runtime_lib_dir)"
if [ -f "$RUNTIME_LIBS/libvulkan.1.dylib" ]; then
    printf '  ok        runtime libs       %s (%s)\n' "$(host_arch)" "$(cat "$RUNTIME_LIBS/VERSION.vulkan" 2>/dev/null || printf 'staged')"
elif VULKAN_DIR="$(vulkan_loader_dir)"; then
    printf '  ok        vulkan loader      %s (host, run make stage-deps)\n' "$VULKAN_DIR"
else
    printf '  missing   vulkan loader      run make stage-deps or install vulkan-loader\n'
    missing_required=$((missing_required + 1))
fi

DXMT="$PION_ROOT/runtime/$(host_arch)/dxmt"
if [ -f "$DXMT/VERSION" ]; then
    printf '  ok        dxmt               %s\n' "$(cat "$DXMT/VERSION")"
else
    printf '  optional  dxmt               not staged, run make fetch-dxmt\n'
fi

printf '\nPatches\n'
for dir in common "$(host_arch)"; do
    count=0
    for p in "$PION_ROOT/patches/$dir"/*.patch; do
        [ -e "$p" ] && count=$((count + 1))
    done
    printf '  %-18s %s patch(es)\n' "$dir" "$count"
done

printf '\n'
if [ "$missing_required" -gt 0 ]; then
    printf '%s required item(s) missing.\n' "$missing_required"
    exit 1
fi

printf 'Ready. Build Wine with make build-wine.\n'
if [ "$missing_optional" -gt 0 ]; then
    printf '%s optional item(s) missing. They do not block the Wine build.\n' "$missing_optional"
fi
