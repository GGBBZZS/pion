#!/usr/bin/env bash
# Shared helpers for the Píon tree.
# Source this file. Do not run it directly.

PION_ROOT="${PION_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# FEX ships no macOS binaries, so both emulator DLLs are built from this pinned
# commit with llvm-mingw. Bump both values together.
PION_FEX_REV="${PION_FEX_REV:-8d41b19f6c16bd2737722db1fc3230b1c2cc902f}"
PION_FEX_VERSION="${PION_FEX_VERSION:-2612.1}"

fex_pin_revision() { printf '%s\n' "$PION_FEX_REV"; }
fex_pin_version() { printf '%s\n' "$PION_FEX_VERSION"; }

log() { printf '[Píon] %s\n' "$*"; }
warn() { printf '[Píon] warning: %s\n' "$*" >&2; }
die() { printf '[Píon] error: %s\n' "$*" >&2; exit 1; }

host_arch() {
    local machine
    machine="$(uname -m)"
    case "$machine" in
        x86_64) printf 'x86_64\n' ;;
        arm64|aarch64) printf 'arm64\n' ;;
        *) die "unsupported host architecture: $machine" ;;
    esac
}

# Wine names its install trees after the Windows architecture, which is not the
# string the rest of the tree uses for the host. The staged runtime keeps
# x86_64/arm64; Wine keeps x86_64/aarch64.
wine_pe_arch() {
    case "$(runtime_arch)" in
        x86_64) printf 'x86_64\n' ;;
        arm64) printf 'aarch64\n' ;;
    esac
}

# The architecture of the Wine binary, not of the shell. An x86_64 archive can
# run on Apple Silicon through Rosetta, where uname says arm64 but every DLL and
# dylib Wine loads has to be x86_64. When Wine is not built yet, fall back to
# the host so status still has something to print.
runtime_arch() {
    local wine binary
    if wine="$(wine_binary 2>/dev/null)"; then
        binary="$(file -b "$wine" 2>/dev/null || true)"
        case "$binary" in
            *arm64*|*Aarch64*) printf 'arm64\n'; return 0 ;;
            *x86_64*) printf 'x86_64\n'; return 0 ;;
        esac
    fi
    host_arch
}

default_prefix() {
    printf '%s/Library/Application Support/pion/prefix\n' "$HOME"
}

dxvk_dir() {
    printf '%s/runtime/%s/dxvk-sarek\n' "$PION_ROOT" "$(runtime_arch)"
}

dxmt_dir() {
    printf '%s/runtime/%s/dxmt\n' "$PION_ROOT" "$(runtime_arch)"
}

# FEX is the CPU emulator Wine loads for Windows programs whose machine is not
# the host machine. The DLLs are Windows PE, built once and shipped for arm64;
# on x86_64 Wine and the CPU agree, so there is nothing to emulate.
fex_dir() {
    printf '%s/runtime/arm64/fex\n' "$PION_ROOT"
}

fex_version() {
    cat "$(fex_dir)/VERSION" 2>/dev/null || printf 'missing'
}

fex_staged_revision() {
    cat "$(fex_dir)/REVISION" 2>/dev/null || printf 'unknown'
}

fex_supported() {
    [ -f "$(fex_dir)/libarm64ecfex.dll" ] && [ -f "$(fex_dir)/libwow64fex.dll" ]
}

runtime_lib_root() {
    printf '%s/runtime/common/lib\n' "$PION_ROOT"
}

# Bundled libraries are split by host architecture. A process only loads dylibs
# that match its own CPU, so one directory per architecture keeps the x86_64
# and arm64 sets from being mixed up.
runtime_lib_dir() {
    printf '%s/%s\n' "$(runtime_lib_root)" "$(runtime_arch)"
}

moltenvk_dir() {
    printf '%s/runtime/common/moltenvk\n' "$PION_ROOT"
}

moltenvk_icd() {
    printf '%s/MoltenVK_icd.json\n' "$(moltenvk_dir)"
}

# Finds the host Vulkan loader. The bundled copy for this architecture wins,
# then a MacPorts or Homebrew prefix. Wine dlopen()s the loader at runtime.
vulkan_loader_dir() {
    local d
    for d in \
        "${VULKAN_LOADER_DIR:-}" \
        "${VULKAN_LIB_DIR:-}" \
        "$(runtime_lib_dir)" \
        /opt/local/lib \
        /usr/local/lib \
        /opt/homebrew/lib
    do
        [ -n "$d" ] || continue
        if [ -f "$d/libvulkan.1.dylib" ] || [ -f "$d/libvulkan.dylib" ]; then
            printf '%s\n' "$d"
            return 0
        fi
    done
    return 1
}

# Prints the existing directories that should be on dyld's fallback path.
# runtime/common/lib/<arch> holds the bundled loader, FreeType and their
# dependencies for this host.
runtime_dyld_dirs() {
    local d
    for d in "$(runtime_lib_dir)" "$(moltenvk_dir)"; do
        [ -d "$d" ] && printf '%s\n' "$d"
    done
}

# Exports the environment Wine needs to reach Vulkan through MoltenVK and to
# load FreeType from the bundle instead of a package manager prefix.
setup_vulkan_env() {
    local icd loader dirs d

    icd="$(moltenvk_icd)"
    export VK_ICD_FILENAMES="$icd"
    export VK_DRIVER_FILES="$icd"

    dirs="$(runtime_dyld_dirs)"
    if loader="$(vulkan_loader_dir)"; then
        case ":$dirs:" in
            *":$loader:"*) ;;
            *) dirs="${dirs:+$dirs:}$loader" ;;
        esac
    else
        warn "Vulkan loader not found. DXVK and D3D12 will likely fail."
    fi

    if [ -n "$dirs" ]; then
        export DYLD_FALLBACK_LIBRARY_PATH="$dirs${DYLD_FALLBACK_LIBRARY_PATH:+:$DYLD_FALLBACK_LIBRARY_PATH}"
    fi
}

# Reads the graphics mode from the environment.
# WineD3D_ON=1 wins over the default. DXVK_SK_ON=1 selects DXVK-Sarek.
# DXMT_ON=1 selects the Metal path. PION_GRAPHICS is the escape hatch for
# scripts and one-off runs.
graphics_mode_from_env() {
    local wined3d="${WineD3D_ON:-0}"
    local dxvk="${DXVK_SK_ON:-0}"
    local dxmt="${DXMT_ON:-0}"
    local chosen=0

    [ "$wined3d" = "1" ] && chosen=$((chosen + 1))
    [ "$dxvk" = "1" ] && chosen=$((chosen + 1))
    [ "$dxmt" = "1" ] && chosen=$((chosen + 1))

    if [ "$chosen" -gt 1 ]; then
        die "More than one graphics mode is set. Pick one of WineD3D_ON, DXVK_SK_ON or DXMT_ON."
    fi
    if [ "$dxmt" = "1" ]; then
        printf 'dxmt\n'
        return 0
    fi
    if [ "$dxvk" = "1" ]; then
        printf 'dxvk-sarek\n'
        return 0
    fi
    if [ "$wined3d" = "1" ]; then
        printf 'wined3d\n'
        return 0
    fi
    if [ -n "${PION_GRAPHICS:-}" ]; then
        case "$PION_GRAPHICS" in
            wined3d|dxvk-sarek|dxmt)
                printf '%s\n' "$PION_GRAPHICS"
                ;;
            *)
                die "PION_GRAPHICS must be wined3d, dxvk-sarek or dxmt"
                ;;
        esac
        return 0
    fi
    # DXVK-Sarek has no arm64 PE build, and every M-series chip has Metal 3, so
    # DXMT is the sensible default for an arm64 Wine. Rosetta runs the x86_64
    # build, which keeps the DXVK-Sarek option.
    if [ "$(runtime_arch)" = "arm64" ]; then
        printf 'dxmt\n'
    else
        printf 'wined3d\n'
    fi
}

# Prints the Wine binary that should be used. Returns non-zero when Wine is
# still unbuilt, which is the normal state right after a fresh fetch.
wine_binary() {
    if [ -n "${WINE_BIN:-}" ]; then
        [ -x "$WINE_BIN" ] || die "WINE_BIN is set but not executable: $WINE_BIN"
        printf '%s\n' "$WINE_BIN"
        return 0
    fi

    local candidate
    for candidate in \
        "$PION_ROOT/dist/wine/bin/wine64" \
        "$PION_ROOT/dist/wine/bin/wine" \
        "$PION_ROOT/vendor/wine/wine64" \
        "$PION_ROOT/vendor/wine/wine"
    do
        if [ -x "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

# Prints the Wine install root that matches wine_binary(). DXMT keeps its
# unix half next to Wine's own libraries, so the launcher needs this path.
wine_root() {
    local wine dir
    wine="$(wine_binary)" || return 1
    dir="$(cd "$(dirname "$wine")" && pwd)"
    if [ "$(basename "$dir")" = "bin" ]; then
        dir="$(dirname "$dir")"
    fi
    printf '%s\n' "$dir"
}

# A prefix counts as ready only once the core DLLs are in place. Wine writes
# system.reg near the start of wineboot, so a run that was interrupted, or one
# that hit Wine's own five minute wait for the boot event, leaves a prefix that
# looks created but cannot start a program.
prefix_is_ready() {
    local sysdir="$1/drive_c/windows/system32"
    [ -f "$1/system.reg" ] &&
        [ -f "$sysdir/kernel32.dll" ] &&
        [ -f "$sysdir/ntdll.dll" ] &&
        [ -f "$sysdir/user32.dll" ]
}

# Stops every process in a prefix. Used when a wineboot left a window nobody
# answered; the next run then starts from the files that are already there.
stop_prefix() {
    local wine="$1" server
    server="$(dirname "$wine")/wineserver"
    [ -x "$server" ] || return 0
    WINEPREFIX="$2" "$server" -k >/dev/null 2>&1 || true
}

# Creates or repairs a prefix. Wine offers to download Mono and Gecko while it
# builds one, and that offer is a dialog: a machine with no answer for it waits
# forever, which is what happens on a fresh CI runner and what a first run on a
# new Mac would do without a network. Both are optional, so the setup run has
# mscoree and mshtml disabled. wineboot resumes a half-built prefix, so a
# second pass finishes what a killed or timed out first pass left behind.
ensure_prefix() {
    local wine="$1" prefix="$2" overrides attempt

    prefix_is_ready "$prefix" && return 0
    log "preparing the Wine prefix at $prefix"
    mkdir -p "$prefix"

    overrides="mscoree,mshtml="
    [ -n "${WINEDLLOVERRIDES:-}" ] && overrides="$overrides;$WINEDLLOVERRIDES"

    for attempt in 1 2 3; do
        WINEDLLOVERRIDES="$overrides" "$wine" wineboot -u || true
        prefix_is_ready "$prefix" && return 0
        if [ "$attempt" -lt 3 ]; then
            warn "the prefix is not complete yet, running wineboot again"
            # Stop everything that still belongs to this prefix first. A
            # wineboot that gave up waiting leaves its own process behind, and
            # the next wineboot would only wait on that one's boot event.
            stop_prefix "$wine" "$prefix"
        fi
    done
    die "could not finish the Wine prefix at $prefix. Remove it and run again."
}

# The new WoW64 mode needs a win64 prefix. macOS no longer runs 32-bit Unix
# processes, so a win32 prefix cannot work here. Drop an inherited WINEARCH
# and refuse an existing 32-bit prefix with a clear message.
wow64_prefix_check() {
    local prefix="$1"
    if [ "${WINEARCH:-}" = "win32" ]; then
        warn "WINEARCH=win32 is not supported on macOS, using a win64 prefix"
        unset WINEARCH
    fi
    if [ -f "$prefix/system.reg" ] && grep -q '^#arch=win32' "$prefix/system.reg"; then
        die "prefix is 32-bit: $prefix. WoW64 needs a win64 prefix; move it aside and run again."
    fi
}

# True when the built Wine carries the 32-bit PE modules that WoW64 loads.
# The Unix side stays 64-bit, which is the only model macOS still supports.
wow64_supported() {
    local root
    root="$(wine_root)" || return 1
    [ -f "$root/lib/wine/i386-windows/ntdll.dll" ]
}

# True for a 32-bit Windows PE file. PE32+ is the 64-bit format.
is_32bit_pe() {
    case "$(file -b "$1" 2>/dev/null || true)" in
        "PE32 executable"*) return 0 ;;
    esac
    return 1
}

# True for an arm64 Windows PE file. A program built for arm64ec also reports
# as x86-64 to `file`, because its COFF header says so on purpose; those are the
# programs FEX is here to run.
is_arm64_pe() {
    case "$(file -b "$1" 2>/dev/null || true)" in
        *Aarch64*|*ARM64*) return 0 ;;
    esac
    return 1
}

# Wine registers its Vulkan ICD through regsvr32. wineboot usually does it,
# but a marker keeps the call out of the hot path and survives old prefixes.
ensure_vulkan_registered() {
    local wine="$1"
    local prefix="$2"
    local marker="$prefix/.pion/vulkan-ready"

    [ -f "$marker" ] && return 0
    mkdir -p "$prefix/.pion"
    if "$wine" regsvr32 /s winevulkan >/dev/null 2>&1; then
        : > "$marker"
    else
        warn "could not register winevulkan. Vulkan games may fail."
    fi
}

# FEX is a pair of Windows DLLs that Wine loads out of the prefix, not out of
# its own lib directory. Copy them into system32 and point the two Wow64
# registry values at them. Without this, an arm64 Wine meets an x86_64 program
# and stops at xtajit64.dll, which Wine does not ship.
ensure_fex() {
    local wine="$1"
    local prefix="$2"
    local src sysdir marker version dll changed=0

    [ "$(runtime_arch)" = "arm64" ] || return 0
    fex_supported || return 0

    src="$(fex_dir)"
    sysdir="$prefix/drive_c/windows/system32"
    [ -d "$sysdir" ] || return 0

    for dll in libarm64ecfex.dll libwow64fex.dll; do
        if ! cmp -s "$src/$dll" "$sysdir/$dll"; then
            cp -f "$src/$dll" "$sysdir/$dll"
            changed=1
        fi
    done

    version="$(fex_version)"
    marker="$prefix/.pion/fex"
    if [ "$changed" = "1" ] || [ "$(cat "$marker" 2>/dev/null)" != "$version" ]; then
        mkdir -p "$prefix/.pion"
        "$wine" reg add 'HKLM\Software\Microsoft\Wow64\amd64' /ve /d libarm64ecfex.dll /f >/dev/null 2>&1 ||
            warn "could not register the x86_64 FEX emulator"
        "$wine" reg add 'HKLM\Software\Microsoft\Wow64\x86' /ve /d libwow64fex.dll /f >/dev/null 2>&1 ||
            warn "could not register the 32-bit FEX emulator"
        printf '%s\n' "$version" > "$marker"
    fi
}

# Copies the staged DXVK-Sarek DLLs into the prefix and records them in a
# manifest so a later switch back to WineD3D can undo the change cleanly.
install_dxvk_dlls() {
    local prefix="$1"
    local arch src state backup manifest old_manifest
    local spec variant dest_name src_dir dest_dir dll name rel modules managed

    arch="$(runtime_arch)"
    src="$(dxvk_dir)"
    state="$prefix/.pion"
    backup="$state/dll-backup"
    manifest="$state/dxvk-files"
    old_manifest="$state/dxvk-files.old"

    if [ ! -d "$src/x64" ] && [ ! -d "$src/x32" ]; then
        die "no DXVK-Sarek DLLs staged for $arch. Run scripts/fetch-dxvk-sarek.sh first."
    fi

    mkdir -p "$state" "$backup"

    # Keep the previous manifest around while we copy. It tells us which files
    # are already DXVK's, so a second install does not mistake them for Wine
    # originals and back them up as if they need to be restored later.
    if [ -f "$manifest" ]; then
        mv "$manifest" "$old_manifest"
    else
        : > "$old_manifest"
    fi
    : > "$manifest"
    modules=""

    for spec in "x64:system32" "x32:syswow64"; do
        variant="${spec%%:*}"
        dest_name="${spec##*:}"
        src_dir="$src/$variant"
        [ -d "$src_dir" ] || continue
        dest_dir="$prefix/drive_c/windows/$dest_name"
        [ -d "$dest_dir" ] || continue

        for dll in "$src_dir"/*.dll; do
            [ -e "$dll" ] || continue
            name="$(basename "$dll")"
            rel="$dest_name/$name"

            managed=0
            if grep -qxF "$rel" "$old_manifest" 2>/dev/null; then
                managed=1
            fi

            if [ -e "$dest_dir/$name" ] && [ ! -e "$backup/$rel" ] \
                && [ "$managed" -eq 0 ] && ! cmp -s "$dest_dir/$name" "$dll"; then
                mkdir -p "$(dirname "$backup/$rel")"
                mv "$dest_dir/$name" "$backup/$rel"
            fi

            cp -f "$dll" "$dest_dir/$name"
            printf '%s\n' "$rel" >> "$manifest"

            name="${name%.dll}"
            case ",$modules," in
                *",$name,"*) ;;
                *) modules="${modules:+$modules,}$name" ;;
            esac
        done
    done

    rm -f "$old_manifest"

    [ -s "$manifest" ] || die "DXVK-Sarek could not be installed into $prefix"
    GRAPHICS_DLL_OVERRIDES="${modules}=n,b"
}

# Removes the DLLs recorded in the manifest and puts back anything that was
# there before DXVK-Sarek touched the prefix.
remove_dxvk_dlls() {
    local prefix="$1"
    local state backup manifest rel target

    state="$prefix/.pion"
    backup="$state/dll-backup"
    manifest="$state/dxvk-files"

    [ -f "$manifest" ] || return 0

    while IFS= read -r rel; do
        [ -n "$rel" ] || continue
        target="$prefix/drive_c/windows/$rel"
        rm -f "$target"
        if [ -e "$backup/$rel" ]; then
            mkdir -p "$(dirname "$target")"
            mv "$backup/$rel" "$target"
        fi
    done < "$manifest"

    rm -f "$manifest"
}

# Copies one file into the Wine install, keeping the original in a backup
# directory. The old manifest prevents a second install from backing up a
# file that DXMT already owns.
install_wine_file() {
    local root="$1" rel="$2" src="$3" backup="$4" manifest="$5" old_manifest="$6"
    local target="$root/$rel" managed=0

    grep -qxF "$rel" "$old_manifest" 2>/dev/null && managed=1

    if [ -e "$target" ] && [ ! -e "$backup/$rel" ] \
        && [ "$managed" -eq 0 ] && ! cmp -s "$target" "$src"; then
        mkdir -p "$(dirname "$backup/$rel")"
        mv "$target" "$backup/$rel"
    fi

    mkdir -p "$(dirname "$target")"
    cp -f "$src" "$target"
    printf '%s\n' "$rel" >> "$manifest"
}

# DXMT is split in two. d3d10core, d3d11, dxgi and winemetal.dll live in the
# prefix, while winemetal.so has to sit next to Wine's own unix libraries.
install_dxmt_files() {
    local prefix="$1"
    local arch pe_arch src state backup manifest old_manifest
    local win_root win_state win_backup win_manifest win_old_manifest
    local dll rel managed

    arch="$(runtime_arch)"
    pe_arch="$(wine_pe_arch)"
    src="$(dxmt_dir)"
    state="$prefix/.pion"
    backup="$state/dxmt-backup"
    manifest="$state/dxmt-files"
    old_manifest="$state/dxmt-files.old"

    if [ ! -d "$src/x64" ] || [ ! -f "$src/unix/winemetal.so" ]; then
        die "DXMT is not staged for $arch. Run scripts/fetch-dxmt.sh first."
    fi

    win_root="$(wine_root)" || die "DXMT needs a built Wine tree"
    win_state="$win_root/.pion"
    win_backup="$win_state/dxmt-backup"
    win_manifest="$win_state/dxmt-files"
    win_old_manifest="$win_state/dxmt-files.old"

    mkdir -p "$state" "$backup" "$win_state" "$win_backup"

    if [ -f "$manifest" ]; then
        mv "$manifest" "$old_manifest"
    else
        : > "$old_manifest"
    fi
    : > "$manifest"

    for dll in d3d10core.dll d3d11.dll dxgi.dll winemetal.dll; do
        [ -f "$src/x64/$dll" ] || die "DXMT is missing $dll"
        rel="system32/$dll"
        managed=0
        grep -qxF "$rel" "$old_manifest" 2>/dev/null && managed=1

        if [ -e "$prefix/drive_c/windows/system32/$dll" ] && [ ! -e "$backup/$rel" ] \
            && [ "$managed" -eq 0 ] \
            && ! cmp -s "$prefix/drive_c/windows/system32/$dll" "$src/x64/$dll"; then
            mkdir -p "$(dirname "$backup/$rel")"
            mv "$prefix/drive_c/windows/system32/$dll" "$backup/$rel"
        fi

        cp -f "$src/x64/$dll" "$prefix/drive_c/windows/system32/$dll"
        printf '%s\n' "$rel" >> "$manifest"
    done
    rm -f "$old_manifest"

    if [ -f "$win_manifest" ]; then
        mv "$win_manifest" "$win_old_manifest"
    else
        : > "$win_old_manifest"
    fi
    : > "$win_manifest"

    install_wine_file "$win_root" "lib/wine/$pe_arch-unix/winemetal.so" \
        "$src/unix/winemetal.so" "$win_backup" "$win_manifest" "$win_old_manifest"
    install_wine_file "$win_root" "lib/wine/$pe_arch-windows/winemetal.dll" \
        "$src/x64/winemetal.dll" "$win_backup" "$win_manifest" "$win_old_manifest"
    rm -f "$win_old_manifest"

    [ -s "$manifest" ] || die "DXMT could not be installed into $prefix"
    GRAPHICS_DLL_OVERRIDES='d3d10core,d3d11,dxgi=n,b'
}

# Undoes install_dxmt_files in the prefix and in the Wine tree.
remove_dxmt_files() {
    local prefix="$1"
    local state backup manifest rel target
    local win_root win_state win_backup win_manifest

    state="$prefix/.pion"
    backup="$state/dxmt-backup"
    manifest="$state/dxmt-files"

    if [ -f "$manifest" ]; then
        while IFS= read -r rel; do
            [ -n "$rel" ] || continue
            target="$prefix/drive_c/windows/$rel"
            rm -f "$target"
            if [ -e "$backup/$rel" ]; then
                mkdir -p "$(dirname "$target")"
                mv "$backup/$rel" "$target"
            fi
        done < "$manifest"
        rm -f "$manifest"
    fi
    rm -f "$state/dxmt-files.old"

    if win_root="$(wine_root 2>/dev/null)"; then
        win_state="$win_root/.pion"
        win_backup="$win_state/dxmt-backup"
        win_manifest="$win_state/dxmt-files"

        if [ -f "$win_manifest" ]; then
            while IFS= read -r rel; do
                [ -n "$rel" ] || continue
                target="$win_root/$rel"
                rm -f "$target"
                if [ -e "$win_backup/$rel" ]; then
                    mkdir -p "$(dirname "$target")"
                    mv "$win_backup/$rel" "$target"
                fi
            done < "$win_manifest"
            rm -f "$win_manifest"
        fi
        rm -f "$win_state/dxmt-files.old"
    fi
}

# Applies a graphics mode to the prefix and exports GRAPHICS_DLL_OVERRIDES.
apply_graphics_mode() {
    local mode="$1"
    local prefix="$2"
    local state

    state="$prefix/.pion"
    mkdir -p "$state"

    case "$mode" in
        wined3d)
            remove_dxvk_dlls "$prefix"
            remove_dxmt_files "$prefix"
            printf 'wined3d\n' > "$state/graphics-mode"
            GRAPHICS_DLL_OVERRIDES='d3d8,d3d9,d3d10core,d3d11,dxgi,ddraw=b'
            ;;
        dxvk-sarek)
            if [ "$(runtime_arch)" = "arm64" ]; then
                die "DXVK-Sarek has no arm64 PE build. Use DXMT_ON=1 or WineD3D_ON=1."
            fi
            remove_dxmt_files "$prefix"
            install_dxvk_dlls "$prefix"
            printf 'dxvk-sarek\n' > "$state/graphics-mode"
            ;;
        dxmt)
            remove_dxvk_dlls "$prefix"
            install_dxmt_files "$prefix"
            printf 'dxmt\n' > "$state/graphics-mode"
            ;;
        *)
            die "unknown graphics mode: $mode"
            ;;
    esac

    export GRAPHICS_DLL_OVERRIDES
}
