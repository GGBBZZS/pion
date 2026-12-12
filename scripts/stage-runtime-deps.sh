#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

# Copies the host libraries Wine dlopen()s into runtime/common/lib/<arch> and
# points them at each other with @loader_path. After this runs, the built Wine
# tree does not need MacPorts or Homebrew to start. The staging step still reads
# the libraries from an installed prefix once, so run it on each architecture
# you want to ship. Set PION_STAGE_ARCH to stage a set for another architecture
# when the libraries are already unpacked somewhere.

DEST="$(runtime_lib_root)/${PION_STAGE_ARCH:-$(host_arch)}"
ARCH="$(basename "$DEST")"
MANIFEST="$DEST/MANIFEST"

candidate_lib_dirs() {
    local d f
    for d in \
        ${PION_DEP_LIB_DIR:-} \
        /opt/local/lib \
        /usr/local/lib \
        /opt/homebrew/lib \
        "$HOME/.local/lib"
    do
        [ -d "$d" ] && printf '%s\n' "$d"
    done
    # Homebrew keeps some of these keg-only, which means the files are only
    # under opt/<formula>/lib and never appear in the shared lib directory.
    if command -v brew >/dev/null 2>&1; then
        for f in freetype vulkan-loader krb5 ffmpeg; do
            d="$(brew --prefix "$f" 2>/dev/null || true)"
            [ -n "$d" ] && [ -d "$d/lib" ] && printf '%s\n' "$d/lib"
        done
    fi
}

find_source_lib() {
    local name="$1" d
    while IFS= read -r d; do
        if [ -f "$d/$name" ]; then
            printf '%s\n' "$d/$name"
            return 0
        fi
    done < <(candidate_lib_dirs)
    return 1
}

is_system_dep() {
    case "$1" in
        /usr/lib/*|/System/*|@rpath/*|@loader_path/*|@executable_path/*) return 0 ;;
        *) return 1 ;;
    esac
}

# Prints the direct dependencies of a Mach-O file that are not system
# libraries. The first line of otool -L is the file itself, so skip it.
direct_deps() {
    local file="$1" line dep
    otool -L "$file" 2>/dev/null | tail -n +2 | while IFS= read -r line; do
        dep="$(printf '%s\n' "$line" | sed 's/^[[:space:]]*//' | awk '{print $1}')"
        [ -n "$dep" ] || continue
        is_system_dep "$dep" && continue
        printf '%s\n' "$dep"
    done
}

copied_names() {
    find "$DEST" -maxdepth 1 -type f -name '*.dylib' -exec basename {} \;
}

rewrite_links() {
    local file="$1" base dep name
    base="$(basename "$file")"

    if otool -D "$file" 2>/dev/null | grep -q '/'; then
        install_name_tool -id "@loader_path/$base" "$file"
    fi

    while IFS= read -r dep; do
        [ -n "$dep" ] || continue
        name="$(basename "$dep")"
        if [ -f "$DEST/$name" ]; then
            install_name_tool -change "$dep" "@loader_path/$name" "$file" 2>/dev/null || true
        fi
    done < <(direct_deps "$file")

    if command -v codesign >/dev/null 2>&1; then
        codesign --force --sign - --timestamp=none "$file" >/dev/null 2>&1 || true
    fi
}

stage_lib() {
    local src="$1" name dest
    name="$(basename "$src")"
    dest="$DEST/$name"

    [ -f "$dest" ] && return 0
    cp -L "$src" "$dest"
    chmod 755 "$dest"
    printf '%s\n' "$name"
}

# Resolves a dependency path to a file, even when otool reports the install
# name rather than the symlink that exists on disk.
resolve_dep() {
    local dep="$1" name
    name="$(basename "$dep")"
    [ -f "$dep" ] && { printf '%s\n' "$dep"; return 0; }
    find_source_lib "$name"
}

rm -rf "$DEST"
mkdir -p "$DEST"
: > "$MANIFEST"

# The required set: the Vulkan loader and FreeType. Wine dlopen()s both by
# soname, so the basenames have to survive the copy.
roots=()
for name in libvulkan.1.dylib libfreetype.6.dylib; do
    if src="$(find_source_lib "$name")"; then
        roots+=("$src")
    else
        warn "could not find $name in any known prefix"
    fi
done

# Optional modules in the built Wine tree link krb5 and ffmpeg from the same
# prefix. Pick those up when a build already exists.
if [ -d "$PION_ROOT/dist/wine" ]; then
    while IFS= read -r so; do
        while IFS= read -r dep; do
            [ -n "$dep" ] || continue
            case "$dep" in
                *.dylib) src="$(resolve_dep "$dep")" && roots+=("$src") ;;
            esac
        done < <(direct_deps "$so")
    done < <(find "$PION_ROOT/dist/wine/lib/wine" -maxdepth 2 -name '*.so' -type f 2>/dev/null)
fi

[ ${#roots[@]} -gt 0 ] || die "nothing to stage. Install a Vulkan loader and FreeType first."

# Breadth first copy of the closure.
queue=("${roots[@]}")
while [ ${#queue[@]} -gt 0 ]; do
    src="${queue[0]}"
    queue=("${queue[@]:1}")

    name="$(stage_lib "$src")" || true
    [ -n "$name" ] || continue
    printf '%s\n' "$name" >> "$MANIFEST"

    while IFS= read -r dep; do
        [ -n "$dep" ] || continue
        dep_src="$(resolve_dep "$dep")" || continue
        dep_name="$(basename "$dep_src")"
        if [ ! -f "$DEST/$dep_name" ]; then
            queue+=("$dep_src")
        fi
    done < <(direct_deps "$DEST/$name")
done

# Now that every file is present, rewrite the links and signatures.
while IFS= read -r file; do
    rewrite_links "$file"
done < <(find "$DEST" -maxdepth 1 -type f -name '*.dylib')

# Wine's configure checks for -lvulkan, so keep the unversioned name next to
# the versioned library. The runtime still opens the versioned soname.
if [ -f "$DEST/libvulkan.1.dylib" ] && [ ! -e "$DEST/libvulkan.dylib" ]; then
    ln -s libvulkan.1.dylib "$DEST/libvulkan.dylib"
fi

macho_current_version() {
    otool -L "$1" 2>/dev/null | sed -n '2p' | sed -n 's/.*current version \([^)]*\).*/\1/p'
}

vulkan_version="$(macho_current_version "$DEST/libvulkan.1.dylib")"
printf 'vulkan-loader %s\n' "${vulkan_version:-bundled}" > "$DEST/VERSION.vulkan"

if [ -f "$DEST/libfreetype.6.dylib" ]; then
    ft_version="$(macho_current_version "$DEST/libfreetype.6.dylib")"
    printf 'freetype %s\n' "${ft_version:-bundled}" > "$DEST/VERSION.freetype"
fi

log "runtime libraries staged for $ARCH in $DEST"
printf '  %s file(s), %s\n' "$(find "$DEST" -maxdepth 1 -type f -name '*.dylib' | wc -l | tr -d ' ')" "$(du -sh "$DEST" | cut -f1)"
printf 'The launcher now prefers this directory before any host prefix.\n'
