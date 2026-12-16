# Building

Wine builds out of tree. The source stays in `vendor/wine` and the build directory is `dist/wine-build`. The install prefix is `dist/wine`, which is where the launcher looks first.

## Dependencies

The basic set is in `configure.sh`. On this machine MacPorts provides bison, flex, pkg-config, ninja, cmake and meson, but the scripts do not hardcode that prefix. Meson and ninja are only needed if you rebuild DXVK-Sarek from source.

```sh
sudo port install meson
```

If you use Homebrew, the equivalent packages are `meson`, `ninja`, `pkg-config`, `bison`, `flex` and `cmake`.

## Runtime libraries

```sh
make stage-deps
```

This copies the Vulkan loader and FreeType, plus their dependencies, into `runtime/common/lib/<arch>`. It rewrites every copied dylib to load its neighbors with `@loader_path` and re-signs them ad hoc. The launcher puts that directory first on `DYLD_FALLBACK_LIBRARY_PATH`.

The directory name follows the host: `x86_64` on an Intel Mac, `arm64` on Apple Silicon. One staging run produces one set, because the libraries it reads come from the local package manager. To stage the other architecture, unpack a matching set of libraries somewhere and point both variables at it:

```sh
PION_STAGE_ARCH=arm64 PION_DEP_LIB_DIR=/path/to/arm64/lib make stage-deps
```

A Wine process only loads the set that matches its own CPU, so the two directories never mix.

Staging reads the libraries from an installed prefix once. After that, the built Wine and the renderers run without MacPorts or Homebrew. Set `PION_DEP_LIB_DIR` if the libraries live somewhere unusual. Run `make stage-deps` again after a Wine rebuild if you want the krb5 and ffmpeg modules from the new build included.

## Wine

```sh
make build-wine
```

The script configures the build tree on the first run, then runs `make -j` and
`make install`. It configures again when the architecture list or the signing
inputs change, and starts over from an empty directory when the architecture set
changes. Delete `dist/wine-build/config.status` or run `make clean` if you need a
fresh configure.

The architecture list depends on the host:

| Host | Default `--enable-archs` |
| --- | --- |
| x86_64 | `i386,x86_64` |
| arm64 | `aarch64,arm64ec,i386` |

Override it with `WINE_ARCHS` when you know what you are doing.

```sh
WINE_ARCHS=i386,x86_64,aarch64 make build-wine
```

On x86_64 the pair `i386,x86_64` is what enables the new WoW64 mode. The Unix side stays 64-bit and the 32-bit Windows programs run as i386 PE modules inside it. macOS has no 32-bit Unix processes, so this is the only way to run them here. The build needs a compiler that can target i686 Windows PE. Wine finds `i686-w64-mingw32-gcc` from MacPorts or Homebrew and falls back to clang. On arm64 the default is `aarch64,arm64ec,i386`; Wine adds the `x86_64` PE tree on its own because ARM64EC modules link against it. `arm64ec` is what lets Wine stay native while FEX translates x86_64 programs.

A WoW64 prefix is always win64. Do not create the prefix with `WINEARCH=win32`, because Wine rejects that on macOS. `./pion --status` prints `wow64: 32-bit PE available` when the build has the i386 modules.

On Apple silicon the same three-architecture list covers 32-bit PE code, so the build does not need a separate toolchain step. On x86_64, Wine finds `i686-w64-mingw32-gcc` from MacPorts or Homebrew and falls back to clang.

Vulkan is the part that fails quietly. `configure` needs the Khronos loader and the MoltenVK headers, or it builds Wine without Vulkan, which leaves DXVK and D3D12 with nothing to talk to. `scripts/build-wine.sh` asks `vulkan_loader_dir()` for the loader, which prefers `runtime/common/lib/<arch>`, then any host prefix, adds that directory to `LDFLAGS` and passes `--with-vulkan`. The staged directory keeps `libvulkan.dylib` as a link to the versioned library so `-lvulkan` resolves. Set `VULKAN_LOADER_DIR` or `VULKAN_LIB_DIR` to override it. After configure, `dist/wine-build/include/config.h` should define `SONAME_LIBVULKAN`. If it does not, stop and fix the loader path before waiting through the full build.

## Apple Silicon

On an arm64 host the build is `--enable-archs=aarch64,arm64ec,i386`. The
resulting Wine runs arm64 Windows programs natively, and x86_64 and 32-bit x86
programs through FEX. Build the emulator first:

```sh
make build-fex
make build-wine
```

`make build-fex` needs `cmake`, `ninja` and llvm-mingw on `PATH`. It checks out
the pinned FEX commit into `vendor/fex`, builds `libarm64ecfex.dll` and
`libwow64fex.dll`, and installs them into `runtime/arm64/fex`. The DLLs are
Windows PE files and cross-build on any Mac.

The loader still needs Apple's cross-architecture entitlement to start on a
stock Mac. `docs/arm64.md` covers the signed routes, including the free-account
`-unmanaged` key and the `PION_ENTITLEMENTS_FILE` variable, and the ad-hoc loader
allowlist that needs no developer account. The archive's `BUILD-INFO` does not
claim the arm64 path works until one of them is in place.

DXVK-Sarek 1.14.1 does not publish arm64 PE DLLs, so the `runtime/arm64` set
stays without it. DXMT is the default renderer, and `DXVK_SK_ON=1` refuses to
run on arm64 instead of copying DLLs that cannot load.

## Patches

Apply patches before building.

```sh
make patches
```

The script applies `patches/common` first, then `patches/<arch>`. Name files with a numeric prefix so the order is obvious. It runs `patch` with `--forward`, so a second run skips a patch that is already in the tree instead of undoing it.

The vendored Wine source is clean, and `make build-wine` does not apply the patches for you. Run `make patches` after a fresh fetch; the release workflow does it before every build.

## Packaging

```sh
./scripts/package-release.sh --arch x86_64 --version 0.1.0
```

The archive lands in `dist/release`, next to a `.sha256` file. It carries the launcher, the Wine install, the runtime set for one architecture, the patches and the docs. The vendor sources and the build directory stay out.

Wine's optional krb5 and ffmpeg modules link the libraries that built them by absolute path. The packaging step adds an `LC_RPATH` for the bundled directory and rewrites those paths to `@rpath`. That only fits when Wine was linked with `-headerpad_max_install_names`, which `scripts/build-wine.sh` now passes. Without it, the rewrite is skipped and the module still resolves through `DYLD_FALLBACK_LIBRARY_PATH`, which the launcher sets. The script prints every dependency it could not absorb.

Build Wine first and run `make stage-deps` again afterwards, so the krb5 and ffmpeg closure is included. An archive is roughly 600 MB and unpacks to about 1.9 GB.

## Builds in CI

`.github/workflows/release.yml` builds both architectures on GitHub runners. The x86_64 job runs on `macos-15-intel`; the arm64 job runs on `macos-26`, because Wine's arm64 loader calls `posix_spawnattr_set_4k_page_size_np`, which first appeared in that SDK.

Homebrew stopped publishing Intel macOS bottles, so the Linux-style "install the dependencies" step is a trap here: on an Intel runner everything except a handful of formulae is compiled from source, and ffmpeg alone takes over an hour. The Intel job therefore installs MacPorts, which still builds binaries for macOS 15 on x86_64, and takes `bison`, `flex` and `freetype` from it into `/opt/local`. That is the same prefix a local build uses, so the install names in the archive match what was tested by hand.

Both jobs link the Vulkan loader and the FreeType dylib from the tracked `runtime/common/lib/<arch>` set instead of the package manager. No staging step runs on the runner, so the archive carries exactly what the repository tracks. The arm64 job stays on Homebrew, where bottles are still published and the same step takes seconds.

Both jobs use llvm-mingw, downloaded as a release tarball. It is the only ready-made compiler bundle that covers i686, x86_64, aarch64 and arm64ec Windows, and Wine's configure accepts it for all four. The arm64 job builds the FEX emulator DLLs before Wine, so the archive can run x86 programs without Rosetta.

Push a tag that starts with `v` to build both archives and publish them as a pre-release. Run the workflow by hand with `publish` off to keep the archives as workflow artifacts only. The arm64 job can sit in the queue for a while and sometimes gets cancelled when no `macos-26` runner is free; re-run the failed jobs when that happens.

## Common problems

A stale `config.status` after adding a dependency shows up as a configure error. Remove the build directory and try again.

A missing SDK header usually means the Command Line Tools are old. Update them before chasing anything else.

A Wine build can take a long time on a laptop. Use all cores with `make -j$(sysctl -n hw.ncpu)`, which the script already does.

If the launcher cannot find Wine, run `./pion --status`. It prints the candidates it checks and whether each one exists.
