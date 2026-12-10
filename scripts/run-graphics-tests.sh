#!/usr/bin/env bash
set -euo pipefail

PION_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
source "$PION_ROOT/scripts/common.sh"

usage() {
    cat <<'EOF'
Usage: run-graphics-tests.sh <wined3d|dxvk-sarek|dxmt> [api ...]

Runs the AIO Graphics Test benchmark for each API. With no list it uses a
short set for the mode: vk gl dx7 dx9 for WineD3D, vk gl dx9 dx11 for
DXVK-Sarek, dx10 dx11 for DXMT.

APIs: vk gl dx12 dx11 dx10 dx9 dx8 dx7 ddraw2d

Environment:
  PION_PREFIX          Wine prefix. Defaults to
                       ~/Library/Application Support/pion/test-prefix
  AIO_EXE              Test executable. Defaults to
                       tests/AIO-Graphics-Test-64bit.exe
  BENCH_SECONDS        Benchmark length. Default 15.
  AUTOCLOSE_SECONDS    Seconds before the test window closes. Default 5.
  TEST_TIMEOUT         Hard timeout per API in seconds. Default 90.
  PION_TEST_RESULTS    Output root. Defaults to ~/Library/Caches/pion-tests.
  DXVK_HUD             Passed through to DXVK when set.
  AIO_EXTRA_ARGS       Extra flags for the test program, for example --force-gl.

Results land in $PION_TEST_RESULTS/<mode>/<api> with a run.log and whatever
report files the test program writes.
EOF
}

run_with_timeout() {
    local seconds="$1"
    shift
    if command -v timeout >/dev/null 2>&1; then
        timeout "$seconds" "$@"
    elif command -v gtimeout >/dev/null 2>&1; then
        gtimeout "$seconds" "$@"
    else
        perl -e 'alarm shift; exec @ARGV or die "exec: $!"' "$seconds" "$@"
    fi
}

[ $# -ge 1 ] || { usage >&2; exit 1; }

mode="$1"
shift

case "$mode" in
    wined3d|dxvk-sarek|dxmt) ;;
    *) usage >&2; exit 1 ;;
esac

apis=("$@")
if [ ${#apis[@]} -eq 0 ]; then
    case "$mode" in
        wined3d) apis=(vk gl dx7 dx9) ;;
        dxvk-sarek) apis=(vk gl dx9 dx11) ;;
        dxmt) apis=(dx10 dx11) ;;
    esac
fi

extra=()
if [ -n "${AIO_EXTRA_ARGS:-}" ]; then
    read -r -a extra <<< "$AIO_EXTRA_ARGS"
fi

exe="${AIO_EXE:-$PION_ROOT/tests/AIO-Graphics-Test-64bit.exe}"
[ -f "$exe" ] || die "test executable not found: $exe"
exe_name="$(basename "$exe")"
bits=32
case "$(file "$exe" 2>/dev/null || true)" in
    *PE32+*) bits=64 ;;
esac

wine="$(wine_binary)" || die "Wine is not built yet. Run make build-wine first."

if [ "$bits" = 32 ] && ! wow64_supported; then
    die "32-bit test needs WoW64 support. Rebuild Wine with --enable-archs=i386,x86_64."
fi

prefix="${PION_PREFIX:-$HOME/Library/Application Support/pion/test-prefix}"
results="${PION_TEST_RESULTS:-$HOME/Library/Caches/pion-tests}"
bench="${BENCH_SECONDS:-15}"
autoclose="${AUTOCLOSE_SECONDS:-5}"
timeout_seconds="${TEST_TIMEOUT:-90}"

export WINEPREFIX="$prefix"
setup_vulkan_env
wow64_prefix_check "$prefix"

if ! prefix_is_ready "$prefix"; then
    log "creating test prefix at $prefix"
    mkdir -p "$prefix"
    "$wine" wineboot -u
fi

ensure_vulkan_registered "$wine" "$prefix"
apply_graphics_mode "$mode" "$prefix"

overrides="${GRAPHICS_DLL_OVERRIDES:-}"
if [ -n "${WINEDLLOVERRIDES:-}" ]; then
    overrides="${overrides};${WINEDLLOVERRIDES}"
fi
export WINEDLLOVERRIDES="$overrides"

export WINEDEBUG="${WINEDEBUG:--all}"
export MVK_CONFIG_LOG_LEVEL="${MVK_CONFIG_LOG_LEVEL:-1}"

log "mode: $mode"
log "prefix: $prefix"
log "binary: $exe_name ($bits-bit)"
log "results: $results"

printf '\n%-8s %-6s %s\n' "api" "exit" "result"
printf '%-8s %-6s %s\n' "---" "----" "------"

for api in "${apis[@]}"; do
    dir="$results/$mode/$api"
    rm -rf "$dir"
    mkdir -p "$dir"
    cp "$exe" "$dir/$exe_name"
    export DXVK_LOG_PATH="$dir"
    export DXMT_LOG_PATH="$dir"

    set +e
    (
        cd "$dir"
        args=(--cube "$api" --bench "$bench" --autoclose "$autoclose")
        if [ ${#extra[@]} -gt 0 ]; then
            args+=("${extra[@]}")
        fi
        run_with_timeout "$timeout_seconds" "$wine" "$exe_name" \
            "${args[@]}" > run.log 2>&1
    )
    rc=$?
    set -e

    # The test writes one txt per benchmark with avg|min|max and a CSV series
    # under "AIO Results/Benchmark". Older builds used the top level.
    summary="no report"
    result_file=""
    if [ -d "$dir/AIO Results/Benchmark" ]; then
        result_file="$(find "$dir/AIO Results/Benchmark" -maxdepth 1 -name '*.txt' | head -1 || true)"
    fi
    if [ -n "$result_file" ] && [ -s "$result_file" ]; then
        IFS='|' read -r avg min max < "$result_file" || true
        summary="avg ${avg} fps (min ${min}, max ${max})"
    elif [ -f "$dir/AIO-Graphics-Test_bench.csv" ]; then
        header="$(grep -a '^# avg_fps' "$dir/AIO-Graphics-Test_bench.csv" 2>/dev/null | head -1 || true)"
        summary="${header:-csv ok}"
    else
        reason="$(grep -aiE 'create_device FAILED|D3D11CreateDevice: Failed|Failed to create a Vulkan|feature levels is supported' "$dir/run.log" 2>/dev/null | head -1 || true)"
        [ -n "$reason" ] && summary="failed: $reason"
    fi

    if [ "$rc" -ne 0 ] && [ -z "$result_file" ]; then
        summary="$summary (exit $rc)"
    fi

    printf '%-8s %-6s %s\n' "$api" "$rc" "$summary"
done

printf '\nLogs and reports: %s/%s\n' "$results" "$mode"
