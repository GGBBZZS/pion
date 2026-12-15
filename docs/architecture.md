# Architecture

The tree is split by job. Wine source lives in `vendor`, built output goes to `dist`, and the pieces that are copied into a prefix at launch live in `runtime`. The sources in `vendor` and the bundled libraries in `runtime` are tracked, so a clone can build and run without downloading anything. The fetch scripts still exist for refreshing a piece from upstream. `dist` is the only large directory that git ignores.

```text
Píon/
├── pion                       main launcher
├── configure.sh               dependency and staging check
├── Makefile                   convenience targets
├── compatibilitytool.vdf      layout parity with Proton, not a working Steam tool
├── patches/
│   ├── common/                patches for every architecture
│   ├── x86_64/                Intel only patches
│   └── arm64/                 Apple silicon only patches
├── runtime/
│   ├── common/
│   │   ├── lib/
│   │   │   ├── x86_64/        loader, FreeType and closure for Intel and Rosetta
│   │   │   └── arm64/         loader, FreeType and closure for native arm64
│   │   └── moltenvk/          universal libMoltenVK and its ICD manifest
│   ├── x86_64/
│   │   ├── dxvk-sarek/
│   │   │   ├── x64/           PE DLLs for 64-bit games
│   │   │   └── x32/           PE DLLs for 32-bit games
│   │   ├── dxmt/
│   │   │   ├── x64/           PE DLLs for 64-bit games
│   │   │   └── unix/          winemetal.so for the Wine tree
│   │   └── wined3d/           notes, WineD3D comes from the Wine build
│   └── arm64/
│       ├── dxvk-sarek/        empty until an arm64 build exists
│       ├── dxmt/              arm64 DXMT build
│       ├── fex/               FEX emulator DLLs built by make build-fex
│       └── wined3d/           notes
├── vendor/
│   ├── wine/                  Wine 12.0-rc1 source
│   ├── dxvk-sarek/            DXVK-Sarek source at v1.14.1
│   └── moltenvk/              MoltenVK release tree
├── scripts/
│   ├── common.sh              shared shell helpers
│   ├── fetch-wine.sh
│   ├── fetch-dxvk-sarek.sh
│   ├── fetch-dxmt.sh
│   ├── fetch-fex.sh
│   ├── fetch-moltenvk.sh
│   ├── stage-runtime-deps.sh  bundle loader and FreeType into runtime/common/lib/<arch>
│   ├── fetch-all.sh
│   ├── apply-patches.sh
│   ├── build-wine.sh
│   ├── build-fex.sh
│   ├── graphics-select.sh
│   └── run-graphics-tests.sh  AIO Graphics Test harness
├── docs/
├── tests/                     AIO Graphics Test binary and notes
├── files/                     extra runtime files for later
└── dist/                      build output
```

## How a launch works

1. `pion` picks a graphics mode from the environment or from `--graphics`. The arm64 build defaults to DXMT.
2. It finds a built Wine binary in `dist/wine/bin`, or stops with a clear message.
3. It creates the prefix with `wineboot -u` when `system.reg` is missing.
4. On arm64 it copies the FEX emulator DLLs into the prefix and points the two `Wow64` registry values at them.
5. It calls `setup_vulkan_env` and `apply_graphics_mode` from `scripts/common.sh`. The first one exports the MoltenVK ICD and puts the bundled runtime libraries first on `DYLD_FALLBACK_LIBRARY_PATH`.
6. It exports `WINEDLLOVERRIDES`, the Vulkan ICD paths, the loader search path and the DXVK state cache path.
7. It runs the game with `exec`.

The prefix lives outside the tree by default, at `~/Library/Application Support/pion/prefix`. That keeps large prefixes away from the source and makes it easy to throw one away.

## Why the prefix is modified

DXVK needs native PE DLLs in `system32` and `syswow64`. Wine's builtin DLLs live in the Wine install, not in the prefix, so the launcher can add and remove the native ones without rebuilding anything. DXMT adds `winemetal.so` and `winemetal.dll` to the Wine install as well, because its unix half has to sit next to Wine's own libraries.

Every copy is written to `.pion/dxvk-files` or `.pion/dxmt-files` inside the prefix. Old files are moved to `.pion/dll-backup` or `.pion/dxmt-backup` before they are replaced. The installer reads the previous manifest first, so re-applying a mode does not back up that mode's own DLLs as if they were Wine originals. The WineD3D mode reads both manifests, deletes the native files and restores the backups. No hidden state hangs around.
