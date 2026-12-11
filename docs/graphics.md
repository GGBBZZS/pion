# Graphics

Three renderers are available and only one is active at a time.

WineD3D ships inside Wine. It translates Direct3D to OpenGL and needs no extra files. On macOS the OpenGL implementation stops at 4.1, so WineD3D covers Direct3D 7 and 9 but not the feature levels that need OpenGL 4.3. It is still the safe default for older games.

DXVK-Sarek translates Direct3D 8, 9, 10 and 11 to Vulkan. MoltenVK then turns Vulkan into Metal calls. Direct3D 9, 10 and 11 work on this stack. The 64-bit `d3d8` wrapper is present but did not produce a frame in the test run.

DXMT translates Direct3D 10 and 11 straight to Metal with no Vulkan step. It needs Metal 3, macOS 14 or newer and a 64-bit game, so it does not run on the Intel test machine. The mode is wired up for the first Metal 3 host.

Architecture narrows the choice. DXVK-Sarek 1.14.1 ships x86 and x86_64 PE DLLs but no arm64 build, so a native arm64 Wine gets WineD3D and DXMT only. An x86_64 Wine under Rosetta on Apple Silicon uses the x86_64 runtime set and has all three renderers.

## Switching

```sh
WineD3D_ON=1 ./pion game.exe
DXVK_SK_ON=1 ./pion game.exe
DXMT_ON=1 ./pion game.exe
```

If none of the variables is set, the launcher uses WineD3D. If more than one is set, it stops instead of guessing.

You can also use the launcher flag, which wins over the environment:

```sh
./pion --graphics dxvk-sarek game.exe
./pion --graphics dxmt game.exe
```

The helper script works on an existing prefix without starting a game:

```sh
scripts/graphics-select.sh dxvk-sarek
scripts/graphics-select.sh dxmt
scripts/graphics-select.sh wined3d
scripts/graphics-select.sh status
```

## What the switch actually changes

For DXVK-Sarek, the launcher copies the staged DLLs into the prefix:

```text
runtime/x86_64/dxvk-sarek/x64/*.dll  ->  prefix/drive_c/windows/system32
runtime/x86_64/dxvk-sarek/x32/*.dll  ->  prefix/drive_c/windows/syswow64
```

It then sets `WINEDLLOVERRIDES` to load those modules as native first, with the builtin as fallback. Existing files are moved into `.pion/dll-backup` before they are replaced. The installer reads the previous manifest before it copies, so calling it twice in DXVK mode does not back up DXVK's own DLLs as if they were Wine originals.

For WineD3D, the launcher reads `.pion/dxvk-files` and `.pion/dxmt-files`, removes the copied DLLs, restores the backups and forces the builtin modules with `WINEDLLOVERRIDES`.

DXMT is split across two places. Its Windows DLLs go into the prefix, and `winemetal.so` and `winemetal.dll` go next to Wine's own libraries so the unix side can be loaded:

```text
runtime/x86_64/dxmt/x64/*.dll        ->  prefix/drive_c/windows/system32
runtime/x86_64/dxmt/unix/winemetal.so ->  dist/wine/lib/wine/x86_64-unix
runtime/x86_64/dxmt/x64/winemetal.dll ->  dist/wine/lib/wine/x86_64-windows
```

The installer keeps the same backup and manifest rules as DXVK. Files it already owns are not backed up a second time. Switching away removes everything it copied and restores what was there before, including anything it replaced inside the Wine tree.

## MoltenVK

`runtime/common/moltenvk` holds a universal `libMoltenVK.dylib` for x86_64 and arm64, plus `MoltenVK_icd.json`. The launcher exports `VK_ICD_FILENAMES` and `VK_DRIVER_FILES` so the ICD is easy to find.

Wine's `winevulkan` is itself an ICD, not a full loader. On macOS it needs the Khronos Vulkan loader, usually `libvulkan.1.dylib`, to enumerate ICDs and hand calls to MoltenVK. `make stage-deps` copies that loader into `runtime/common/lib/<arch>` and rewrites it to load its dependencies with `@loader_path`. The launcher puts that directory first on `DYLD_FALLBACK_LIBRARY_PATH`, so the runtime works without MacPorts or Homebrew. `vulkan_loader_dir()` in `scripts/common.sh` prefers the bundle for the current architecture and falls back to a host prefix when it is missing.

The MoltenVK manifest needs one adjustment on macOS. Upstream marks the driver with `"is_portability_driver" : true`, which makes the Khronos loader require every application to enable `VK_KHR_portability_enumeration`. DXVK does not enable it, so instance creation fails with `Found no drivers`. `scripts/fetch-moltenvk.sh` strips that field, and the staged copy here already has it removed. If MoltenVK is fetched again, check the manifest before blaming DXVK.

## Useful knobs

DXVK has a HUD that makes performance testing less blind.

```sh
DXVK_HUD=fps,devinfo DXVK_SK_ON=1 ./pion game.exe
```

DXVK-Sarek reads `dxvk.conf` from the game directory, the prefix or the current directory. The MoltenVK specific sampler fix is on by default when MoltenVK is detected:

```ini
d3d9.splitSamplerSlots = Auto
```

`DXVK_STATE_CACHE_PATH` is set to `$prefix/.pion/dxvk-cache` by the launcher, so shader state survives between runs.

## Metal 2 and DXMT

DXMT takes a different route than the other two. It skips Vulkan and MoltenVK and talks to Metal through its own `winemetal` bridge. That path needs Metal 3, so it does not run on a Metal 2 Mac. With Metal 2 the practical choices are WineD3D for compatibility and DXVK-Sarek for speed. On a Metal 3 machine, DXMT is the third option for Direct3D 10 and 11.

DXMT does not cover Direct3D 9 or 12. Keep DXVK-Sarek around for Direct3D 9 and 12 even on Metal 3.

`make fetch-dxmt` stages the release for x86_64 and arm64. The release is 64-bit only, so a 32-bit game stays on WineD3D or DXVK-Sarek.

## Unity and app icons

Wine's macOS driver builds the dock icon from a list that Windows fills during startup. The callback used to leave its result on the Windows thread stack, and `create_app_icon_images()` read it after making more Win32 calls. Those calls overwrote the list, so a Unity icon could arrive with a bogus height. The large allocation threw inside `pthread_once`, and the once gate never reopened. Every later call that needed the desktop window blocked, which is why Unity could sit forever before its first frame. The common patch copies the list into a local array immediately and ignores entries with no icon or zero dimensions.

## When the window stays black

Check the Wine build first. DXVK can only draw if Wine presents a Vulkan surface through the macOS driver. Wine 12.0-rc1 has that driver in `dlls/winemac.drv/vulkan.c`, but a broken or old build will produce a black window with no shader errors. After that, check that the Vulkan loader is present and that `VK_ICD_FILENAMES` points at the MoltenVK manifest without `is_portability_driver`.

A live process with a black window and low CPU may be waiting in the Metal compiler instead. Sample it with `sample <pid> 1`, then look for `MVKMetalCompiler` or `MVKShaderLibrary` on a DXVK thread. That is a MoltenVK stall, not a Wine window problem, and changing DXVK's D3D options will not move it. On the Intel UHD 770, Slendytubbies 3 shows this pattern.

The Intel driver can fail harder than a stall. Megabonk produced a kernel panic in `AppleIntelTGLGraphics` with `submitToRing: Work queue failure detected`, which reboots the machine. DXVK thread limits and a frame cap do not protect against that, because the fault is below DXVK. Keep unsafe titles away from this GPU or wait for the Metal 3 path.
