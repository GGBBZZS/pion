# Testing

The first graphics target is the AIO Graphics Test binary. It renders the same cube through several APIs and has a command line mode, which makes it usable from a script without clicking anything.

## What each backend proves

| Backend | Path |
| --- | --- |
| `vk` | native Vulkan through Wine, the Khronos loader and MoltenVK |
| `gl` | OpenGL through the macOS driver |
| `dx7` | DirectDraw and Direct3D 7 through Wine's ddraw and WineD3D |
| `dx8` | D3D8 through DXVK-Sarek's 64-bit `d3d8`, or Wine's builtin where it exists |
| `dx9` | D3D9 through WineD3D, or DXVK-Sarek when enabled |
| `dx10` | D3D10 through WineD3D, DXVK-Sarek or DXMT when enabled |
| `dx11` | D3D11 through WineD3D, DXVK-Sarek or DXMT when enabled |
| `dx12` | D3D12 through vkd3d and Vulkan in every mode |

D3D12 does not change when you switch renderers because every mode uses vkd3d for it. DX7 does not change either for a 64-bit game because DXVK-Sarek's 64-bit set has no ddraw DLL. DXMT only covers D3D10 and D3D11, so its row is narrow on purpose. The comparison that matters is D3D9 through D3D11, plus the two native APIs.

## Running

```sh
# WineD3D baseline
scripts/run-graphics-tests.sh wined3d vk gl dx7 dx8 dx9 dx10 dx11 dx12

# DXVK-Sarek over Vulkan
scripts/run-graphics-tests.sh dxvk-sarek vk gl dx8 dx9 dx10 dx11 dx12

# DXMT, on a Metal 3 machine
scripts/run-graphics-tests.sh dxmt dx10 dx11
```

With no API list the harness runs a short set for the mode: `vk gl dx7 dx9` for WineD3D, `vk gl dx9 dx11` for DXVK-Sarek and `dx10 dx11` for DXMT.

The harness creates a test prefix at `~/Library/Application Support/pion/test-prefix`, applies the chosen graphics mode, copies the test binary into a per-API directory and runs it with `--bench` and `--autoclose`. Results go to `~/Library/Caches/pion-tests/<mode>/<api>`.

Each directory holds `run.log`, `AIO-Graphics-Test_startup.log` and an `AIO Results/Benchmark` folder. That folder contains one `.txt` file per run with `avg|min|max` and a CSV with the full frame series. DXVK writes its own `d3d9.log` or `d3d11.log` next to them.

## Useful overrides

```sh
BENCH_SECONDS=30 AUTOCLOSE_SECONDS=3 scripts/run-graphics-tests.sh dxvk-sarek dx11
DXVK_HUD=fps scripts/run-graphics-tests.sh dxvk-sarek dx11
WINEDEBUG=+vulkan scripts/run-graphics-tests.sh wined3d vk
```

`TEST_TIMEOUT` defaults to 90 seconds per API. A backend that hangs is killed and shows a non-zero exit code in the summary.

## 32-bit and WoW64

`make test-wow64` downloads both AIO binaries and runs the 32-bit one through the same harness on WineD3D with `vk` and `dx9`. To try another renderer, point `AIO_EXE` at the 32-bit binary:

```sh
AIO_EXE=tests/AIO-Graphics-Test-32bit.exe scripts/run-graphics-tests.sh dxvk-sarek dx9 dx11
```

The harness prints the bitness it detected from the executable. A 32-bit run needs a Wine build with WoW64; `./pion --status` shows `wow64: 32-bit PE available` when the i386 modules are present. WineD3D and DXVK-Sarek have 32-bit modules. DXMT is 64-bit only, so 32-bit D3D10 and D3D11 stay on WineD3D or DXVK-Sarek.

## Reading the results

Start with the `exit` column. Zero means the process ended cleanly. Then check the report for the average FPS. A backend with no report probably failed before the first present, so read `run.log` next.

For DXVK problems, look for files ending in `_d3d9.log`, `_d3d11.log` or `_dxgi.log` in the API directory. For Vulkan problems, `VK_LOADER_DEBUG=error` and `MVK_CONFIG_LOG_LEVEL=2` make the loader and MoltenVK noisier.

## First run results

A five second run on the Intel i7-12700 / Intel UHD 770 machine gives these averages.

| API | WineD3D | DXVK-Sarek |
| --- | ---: | ---: |
| Vulkan | 503 | 505 |
| OpenGL | 3208 | 2965 |
| Direct3D 7 | 36 | not run |
| Direct3D 8 | fails | fails |
| Direct3D 9 | 2636 | 237 |
| Direct3D 10 | fails | 256 |
| Direct3D 11 | fails | 248 |
| Direct3D 12 | fails | fails |

The WineD3D Direct3D 9 number is high because the workload is a single cube and macOS OpenGL handles it directly. DXVK pays for the Vulkan and Metal translation on every frame, which is why it lands near 240 FPS instead of several thousand. The same gap should shrink on heavier scenes.

Three failures are platform limits rather than setup mistakes. WineD3D cannot create a Direct3D 10 or 11 device because macOS exposes OpenGL 4.1 and wined3d needs 4.3. Wine only builds a 32-bit `d3d8.dll`, so the 64-bit test cannot use a builtin, and DXVK-Sarek's 64-bit `d3d8` exits before the first frame. Direct3D 12 dies in MoltenVK's Metal compiler with `Xe compiler unsupported compute state` on this Intel GPU.

DXMT has no numbers in this table because the test machine has no Metal 3 GPU. `make test-dxmt` runs D3D10 and D3D11 and is ready for the first machine that supports it.

If `vk` fails while `dx11` works under DXVK, the problem is in the loader path, not in the renderer. If `vk` works and `dx11` fails, read the DXVK log first.

## 32-bit results

The 32-bit binary goes through WoW64, so it exercises a different loader path: i386 PE modules inside the 64-bit process. Three second runs on the same machine give these averages.

| API | WineD3D | DXVK-Sarek |
| --- | ---: | ---: |
| Vulkan | 414 | not run |
| Direct3D 9 | 1453 | 226 |
| Direct3D 10 | fails | 259 |
| Direct3D 11 | fails | 282 |

The pattern matches 64-bit. WineD3D is faster on a trivial D3D9 scene because macOS OpenGL draws it directly, and DXVK pays the Vulkan and Metal cost. WineD3D still cannot create D3D10 or D3D11 devices. DXMT is 64-bit only, so 32-bit D3D10 and D3D11 rely on DXVK-Sarek or WineD3D.

## Unity games

Unity titles use a part of Wine that the synthetic tests never touch: the app icon list that `winemac.drv` hands to Cocoa. `create_app_icon_images()` used to keep a pointer to callback data on the Windows thread stack and read it after several more Win32 calls. Those calls reused the stack. In ULTRAKILL the ninth entry became `icon 0x0 width 48 height 16842810`, the allocation failed, and the exception unwound out of `pthread_once`. The once gate stayed poisoned, so Unity's `Windows.Gaming.Input` monitor blocked forever in `get_desktop_window` and the main thread waited on the start event.

The fix copies the entries into a local array before any other Win32 call and skips entries with no icon or zero dimensions. It lives in `patches/common/0001-winemac-copy-app-icon-entries.patch`.

With the fix, ULTRAKILL creates its 1920x1080 window, compiles shaders, loads assets and reaches the menu. Idle CPU stays low. The RUNE `steam_api64` fallback warning is harmless.

Slendytubbies 3 Campaign shows its configuration dialog and starts a 1280x720 Direct3D 11 swapchain. The window stays black on the Intel UHD 770. A sample of the process shows `dxvk-cs` waiting in `MVKMetalCompiler::compile`, inside `MVKShaderLibrary`, so the game is blocked on the Metal shader compiler rather than on Wine. Turning off the DXVK state cache and using one compiler thread did not remove the stall.

Megabonk loads saves, prewarms fonts and creates a Direct3D 11 device, then the GPU driver fails. One run produced `/Library/Logs/DiagnosticReports/Retired/Kernel-2026-12-11-121133.panic` with `panic(cpu 0 ...): "Enter debugger: submitToRing: Work queue failure detected"` in `IGHardwareRingBuffer.cpp`, and the panicked task was `Megabonk.exe`. Another run rebooted the machine without leaving a report. Limiting `dxvk.numCompilerThreads` and `dxvk.numShaderCompilerThreads` to 1 and setting `DXVK_FRAME_RATE=30` did not prevent it, so those limits are not a safety guarantee. The panic is in `AppleIntelTGLGraphics`.

A cautious first run for a new Unity title uses a small window, a frame cap and a single compiler thread:

```sh
DXVK_SK_ON=1 DXVK_FRAME_RATE=30 \
DXVK_CONFIG_FILE="$PWD/.cache/pion-test/dxvk.conf" \
./pion "/path/to/Game.exe" -screen-width 1280 -screen-height 720 -screen-fullscreen 0
```

The config sets `dxvk.numCompilerThreads = 1`, `dxvk.numShaderCompilerThreads = 1` and `dxvk.shaderCompilationMethod = async`. It lowers the load without changing the GPU path.
