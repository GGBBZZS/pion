# Píon

This tree runs Windows games on macOS with a Proton style layout. Wine 12.0-rc1 handles the Windows calls, MoltenVK puts Vulkan on top of Metal, and you can pick WineD3D, DXVK-Sarek or DXMT before every launch. WineD3D and DXVK-Sarek target Metal 2. DXMT needs Metal 3, so it is staged and wired up but not tested on this machine yet.

The name comes from the pion, the particle that César Lattes helped discover. It is a small tribute to Brazilian physics, and it fits a project that sits between Windows calls and Metal.

Day one status: Wine 12.0-rc1 is built, MoltenVK and the Khronos loader are wired up, and the AIO Graphics Test runs through Vulkan, OpenGL and most Direct3D paths. The patch slots are still empty.

## What is staged

| Piece | Version | Where |
| --- | --- | --- |
| Wine source | 12.0-rc1 | `vendor/wine` |
| DXVK-Sarek DLLs | 1.14.1 | `runtime/x86_64/dxvk-sarek` |
| DXVK-Sarek source | 1.14.1 | `vendor/dxvk-sarek` |
| DXMT | 0.81 | `runtime/x86_64/dxmt`, `runtime/arm64/dxmt` |
| MoltenVK | 1.4.2 | `runtime/common/moltenvk` |
| Runtime libs | bundled | `runtime/common/lib` |
| Patches | none yet | `patches/common`, `patches/x86_64`, `patches/arm64` |

## Requirements

You need the Xcode Command Line Tools and a few Unix tools. On this machine bison, flex, pkg-config, ninja and cmake come from MacPorts, but any prefix works. Meson is needed later for a DXVK build, and `configure.sh` will tell you if it is missing.

The built runtime does not need MacPorts or Homebrew. `make stage-deps` copies the Vulkan loader, FreeType and their dependencies into `runtime/common/lib` and rewrites them to load each other with `@loader_path`. After that, Wine finds everything from the bundle, even on a machine without a package manager prefix.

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

The first target is the AIO Graphics Test program, which renders the same cube through Vulkan, OpenGL and Direct3D 7 through 12.

```sh
make test-wined3d
make test-dxvk
make test-dxmt
```

DXMT has not run here yet because this Mac tops out at Metal 2. The target list is in place for the first Metal 3 machine.

Both commands write logs and reports to `~/Library/Caches/pion-tests`. `docs/testing.md` explains the backends, the expected results and where to look when one of them fails.

A five second run on the Intel i7-12700 test machine gives this picture. Numbers are average FPS.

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

WineD3D stops at Direct3D 9 here because macOS exposes OpenGL 4.1 and wined3d wants 4.3 for the higher feature levels. Direct3D 8 is a separate story: Wine only builds a 32-bit `d3d8.dll`, and the 64-bit test binary cannot use it. DXVK-Sarek's 64-bit `d3d8` exists but exits before the first frame. Direct3D 12 fails on this Intel GPU because MoltenVK's Metal shader compiler rejects the compute pipeline. Vulkan, OpenGL and DXVK's Direct3D 9, 10 and 11 paths are the ones that work end to end.

## Patches

Drop patches into `patches/common` when they apply to both architectures. Use `patches/x86_64` or `patches/arm64` for code that only makes sense on one side. Files are applied in name order, so prefix them with `0001-`, `0002-` and so on.

```sh
make patches
scripts/apply-patches.sh --dry-run
scripts/apply-patches.sh --reverse
```

Patches are applied with `-p1` against `vendor/wine`.

## Not done yet

WineD3D cannot do Direct3D 10 or 11 on macOS because the platform stops at OpenGL 4.1. A 64-bit Direct3D 8 game has no Wine builtin to fall back on, and DXVK-Sarek's 64-bit `d3d8` did not finish the test. Direct3D 12 does not run on this Intel GPU because MoltenVK's Metal shader compiler rejects the compute pipeline. DXMT is staged for x86_64 and arm64 but needs Metal 3 and a 64-bit game, so it is untested here. DXVK-Sarek has no arm64 binaries in the 1.14.1 release, so that arm64 runtime slot is empty. Steam on macOS does not run Windows games through a compatibility tool, so `compatibilitytool.vdf` is here for layout parity and future experiments, not as a working Steam integration.

## Licenses

The scripts in this tree are MIT. Vendored pieces keep their own licenses. See `THIRD_PARTY.md`.
