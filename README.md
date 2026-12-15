# Píon

Píon is a build and runtime tool that compiles Wine together with graphics translation layers and architecture-specific patches to run Windows games better on macOS. 

The name comes from the pion, the particle that César Lattes helped discover. It is a small tribute to Brazilian physics, and it fits a project that sits between Windows calls and Metal.

## Downloads

Each pre-release carries two archives, one per CPU. They are self-contained, so a tester unpacks one and runs a game without a toolchain, MacPorts or Homebrew.

- `x86_64` runs on Intel Macs and on Apple Silicon through Rosetta 2. It runs 32-bit and 64-bit Windows programs.
- `arm64` runs on Apple Silicon without Rosetta. Wine is arm64 code, FEX translates x86_64 and 32-bit x86 Windows programs, and native arm64 programs run as they are. See `docs/arm64.md` for the signing step macOS requires.

The release notes list the tested games, the hardware they ran on and the known failures. Build from source if you need a change that is not in the current archive.

## Quick Compatibility Status

| Backend / API | Status | Notes |
| --- | --- | --- |
| **Vulkan** (MoltenVK) | Working | Runs natively over Metal |
| **OpenGL** | Working | Supported via macOS OpenGL 4.1 |
| **Direct3D 7** (WineD3D) | Working | Functional on x86_64 |
| **Direct3D 8** (64-bit) | Broken / Untested | Wine only builds a 32-bit `d3d8.dll`; DXVK-Sarek's 64-bit `d3d8` exits before the first frame |
| **Direct3D 9** | Working | Supported via WineD3D and DXVK-Sarek (x86_64) |
| **Direct3D 10 & 11** (DXVK-Sarek) | Working (x86_64) | Functional on Intel/Metal 2; no official `arm64` binaries in v1.14.1 |
| **Direct3D 10 & 11** (WineD3D) | Unsupported | macOS stops at OpenGL 4.1, whereas WineD3D requires 4.3+ |
| **Direct3D 10 & 11** (DXMT) | Untested | Staged for `x86_64` and `arm64`, but requires Metal 3 hardware |
| **Direct3D 12** | Failing | MoltenVK's Metal shader compiler rejects the compute pipeline on Intel UHD 770 |
| **32-bit programs (WoW64)** | Working (x86_64) | i386 PE modules run inside the 64-bit process; WineD3D and DXVK-Sarek. On arm64 the i386 module needs FEX and the low address space |

## What is staged

| Piece | Version | Where |
| --- | --- | --- |
| Wine source | 12.0-rc1 | `vendor/wine` |
| DXVK-Sarek DLLs | 1.14.1 | `runtime/x86_64/dxvk-sarek` |
| DXVK-Sarek source | 1.14.1 | `vendor/dxvk-sarek` |
| DXMT | 0.81 | `runtime/x86_64/dxmt`, `runtime/arm64/dxmt` |
| FEX | 2612.1 | `runtime/arm64/fex` |
| MoltenVK | 1.4.2 | `runtime/common/moltenvk` |
| Runtime libs | bundled per arch | `runtime/common/lib/x86_64`, `runtime/common/lib/arm64` |
| Patches | 1 common, 1 arm64 | `patches/common`, `patches/x86_64`, `patches/arm64` |

## Requirements

You need the Xcode Command Line Tools and a few Unix tools. On the build machine, `bison`, `flex`, `pkg-config`, `ninja`, and `cmake` come from MacPorts, though any prefix works. `meson` is needed later for a DXVK build, and `configure.sh` will tell you if it is missing.

The built runtime does not need MacPorts or Homebrew. `make stage-deps` copies the Vulkan loader, FreeType, and their dependencies into `runtime/common/lib/<arch>` and rewrites them to load each other with `@loader_path`. The launcher picks the directory that matches the host CPU, so an Intel Mac and an Apple Silicon Mac each get their own set.

## Apple Silicon

The bundled libraries come in two sets. `x86_64` serves Intel Macs and x86_64 Wine under Rosetta. `arm64` serves a native arm64 Wine build on Apple Silicon. Both contain the Khronos loader and FreeType.

A native arm64 Wine runs arm64 Windows programs as they are. For x86_64 and
32-bit x86 programs it loads FEX, which translates the program's instructions
while Wine itself stays native. `runtime/arm64/fex` carries the two FEX
emulator DLLs, and `docs/arm64.md` explains how to build them and why macOS
needs the cross-architecture entitlement before the loader starts. DXMT is the
default renderer on this path because DXVK-Sarek 1.14.1 has no arm64 PE DLLs.
The `x86_64` archive under Rosetta remains the fallback.

## 32-bit programs

Píon builds Wine with the new WoW64 mode, where a 64-bit process runs i386 PE modules. The Intel build compiles them with `--enable-archs=i386,x86_64`, and the arm64 build uses `aarch64,arm64ec,i386`; a win64 prefix accepts 32-bit and 64-bit programs. `WINEARCH=win32` is not supported on macOS, and 16-bit programs do not run. `make test-wow64` downloads the 32-bit AIO test and runs it through the same harness.

## Quick start

```sh
./configure.sh
make fetch
make stage-deps
make build-wine
WineD3D_ON=1 ./pion /path/to/game.exe
DXVK_SK_ON=1 ./pion /path/to/game.exe
DXMT_ON=1 ./pion /path/to/game.exe
```

`make fetch` is safe to run again. It skips anything that is already staged.

The first launch builds the Wine prefix, which takes about a minute on a current Mac. Wine would normally offer to download Mono and Gecko during that step, and on a headless machine the offer waits forever, so the launcher disables both while the prefix is built. A game that needs .NET can still have Mono installed later through `winecfg`.

## Choosing the renderer

The launcher reads one variable at a time. Set `WineD3D_ON=1` for Wine's builtin Direct3D. Set `DXVK_SK_ON=1` for the DXVK-Sarek DLLs. Set `DXMT_ON=1` for DXMT, which translates Direct3D 10 and 11 straight to Metal. Leave all three unset and the launcher falls back to WineD3D. Setting more than one is an error on purpose.

The switch copies DLLs into the Wine prefix and records every file it touches. Going back to WineD3D removes those files and restores anything that was there before. `./pion --status` shows the current state of the prefix.

The name `DXVK-SK_ON` does not work as a shell assignment because of the hyphen. The only name the launcher reads is `DXVK_SK_ON`.

## Layout

```text
pion                   launcher
configure.sh           dependency check
Makefile               small task runner
patches/               patch slots, common first then the host arch
runtime/               staged renderers and MoltenVK
vendor/                downloaded sources
scripts/               fetch, patch, build and graphics helpers
docs/                  notes about the tree
dist/                  build output, created on demand
files/                 extra runtime files for later
```

## Testing

The first validation target is the AIO Graphics Test program, which renders the same cube across Vulkan, OpenGL, and Direct3D 7 through 12. Logs and reports are saved to `~/Library/Caches/pion-tests` (see `docs/testing.md` for details).

```sh
make test-wined3d
make test-dxvk
make test-dxmt
```

**AIO Graphics Test Summary (Intel i7-12700 / UHD 770, Metal 2):**
* **Working:** Vulkan (~505 FPS), OpenGL (~3000 FPS), WineD3D D3D7/D3D9, and DXVK-Sarek D3D9/D3D10/D3D11 (~240–256 FPS).
* **Failing / Untested:** 64-bit D3D8, D3D12 (Metal shader compiler compute pipeline rejection), WineD3D D3D10+ (macOS OpenGL 4.1 limit), and DXMT (requires Metal 3).
* **32-bit (WoW64):** WineD3D Vulkan ~414 FPS and D3D9 ~1453 FPS; DXVK-Sarek D3D9 ~226, D3D10 ~259 and D3D11 ~282 FPS.

The machine behind these numbers and the open hardware slots are listed in [`docs/hardware.md`](docs/hardware.md).

## Tested Games

Pizza Tower runs at 1920x1080 through DXVK-Sarek. The splash screen, pause menu and save data all load, and the game exits cleanly. It is a useful 64-bit Direct3D 11 baseline.

Half-Life 1 runs as a 32-bit WoW64 program with the GoldSrc OpenGL renderer. The main menu and the Black Mesa training level render at the default 640x512 window. This build ignored the `-w` and `-h` flags, so the resolution has to be changed in the video options.

ULTRAKILL reaches its main menu at 1920x1080 through DXVK-Sarek with low idle CPU. The RUNE Steam emulator logs a missing `steam_api64` fallback, but the game keeps running. ULTRAKILL is also what exposed the bad app icon data in `winemac.drv`, which used to stop Unity before its first frame.

Slendytubbies 3 Campaign opens its configuration dialog and creates a 1280x720 Direct3D 11 swapchain. On the Intel UHD 770 the first frame stays black. The process is alive and mostly idle while it waits inside MoltenVK's Metal compiler for a shader, so the menu never appears. A single compiler thread and a disabled DXVK state cache did not change that result.

Megabonk is unsafe on this machine for now. It loads saves, warms fonts and creates a Direct3D 11 device, then the Intel UHD 770 driver can panic. One run left a `Kernel-*.panic` report with `submitToRing: Work queue failure detected` in `IGHardwareRingBuffer.cpp` and `Megabonk.exe` as the panicked task. Another run ended with another reboot. One DXVK compiler thread and a 30 FPS cap did not prevent it, because the failure is in `AppleIntelTGLGraphics`, not in the DXVK thread pool. Test this title only on a machine you can power cycle, or wait for a Metal 3 path.

## Patches

Drop patches into `patches/common` when they apply to both architectures. Use `patches/x86_64` or `patches/arm64` for code that only makes sense on one side. Files are applied in name order, so prefix them with `0001-`, `0002-`, and so on.

```sh
make patches
scripts/apply-patches.sh --dry-run
scripts/apply-patches.sh --reverse
```

Patches are applied with `-p1` against `vendor/wine`.

## Contributing

Read [`CONTRIBUTING.md`](CONTRIBUTING.md) before opening a pull request. Bug reports, hardware reports and feature requests use the templates under `.github/ISSUE_TEMPLATE`. The tested machines and open hardware slots live in [`docs/hardware.md`](docs/hardware.md).

## Roadmap

- [ ] **Validate Build & Hardware Support:** Verify the full build pipeline and test DXMT and native `arm64` execution on Apple Silicon (Metal 3) hardware.
- [x] **Test Real Games:** Unity titles now run through the stack. ULTRAKILL reaches its menu, Slendytubbies 3 exposes a Metal compiler stall, and Megabonk exposes an Intel GPU driver panic.
- [x] **Add Compatibility Patches:** The first common patch fixes Unity app icon data in `winemac.drv`. The other architecture slots are still open.

## Licenses

The scripts in this tree are MIT. Vendored pieces keep their own licenses. See `THIRD_PARTY.md`.
