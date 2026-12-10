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

The script runs `configure` once, then `make -j` and `make install`. Delete `dist/wine-build/config.status` or run `make clean` if you need a fresh configure.

The architecture list depends on the host:

| Host | Default `--enable-archs` |
| --- | --- |
| x86_64 | `i386,x86_64` |
| arm64 | `aarch64` |

Override it with `WINE_ARCHS` when you know what you are doing.

```sh
WINE_ARCHS=i386,x86_64,aarch64 make build-wine
```

On x86_64 the pair `i386,x86_64` is what enables the new WoW64 mode. The Unix side stays 64-bit and the 32-bit Windows programs run as i386 PE modules inside it. macOS has no 32-bit Unix processes, so this is the only way to run them here. The build needs a compiler that can target i686 Windows PE. Wine finds `i686-w64-mingw32-gcc` from MacPorts or Homebrew and falls back to clang. On arm64 the default is `aarch64` only; x86 32-bit programs there need an x86_64 Wine under Rosetta.

A WoW64 prefix is always win64. Do not create the prefix with `WINEARCH=win32`, because Wine rejects that on macOS. `./pion --status` prints `wow64: 32-bit PE available` when the build has the i386 modules.

Building 32-bit PE code on Apple silicon needs a matching cross compiler setup and is not wired up yet. The x86_64 path is the one that matches this machine.

Vulkan is the part that fails quietly. `configure` needs the Khronos loader and the MoltenVK headers, or it builds Wine without Vulkan, which leaves DXVK and D3D12 with nothing to talk to. `scripts/build-wine.sh` asks `vulkan_loader_dir()` for the loader, which prefers `runtime/common/lib/<arch>`, then any host prefix, adds that directory to `LDFLAGS` and passes `--with-vulkan`. The staged directory keeps `libvulkan.dylib` as a link to the versioned library so `-lvulkan` resolves. Set `VULKAN_LOADER_DIR` or `VULKAN_LIB_DIR` to override it. After configure, `dist/wine-build/include/config.h` should define `SONAME_LIBVULKAN`. If it does not, stop and fix the loader path before waiting through the full build.

## Apple Silicon

On an arm64 host the default build is `--enable-archs=aarch64`, so the resulting Wine runs arm64 Windows programs. This is the path that uses `runtime/common/lib/arm64` and can pick WineD3D or DXMT. DXVK-Sarek 1.14.1 does not publish arm64 PE DLLs, so the `runtime/arm64/dxvk-sarek` slot stays empty.

Most Windows games are x86 or x86_64. Wine has no CPU translation layer, so those need an x86_64 Wine running under Rosetta. That build uses `runtime/common/lib/x86_64`, the set that already carries DXVK-Sarek. There are two ways to get it: build on an Intel Mac and copy `dist/wine`, or install an x86_64 toolchain and Homebrew prefix under Rosetta and run the build with `arch -x86_64`. Píon does not automate the Rosetta build yet.

Check which set the launcher sees with `./pion --status`. The `runtime libs` line prints the architecture and the file count.

## Patches

Apply patches before building.

```sh
make patches
```

The script applies `patches/common` first, then `patches/<arch>`. Name files with a numeric prefix so the order is obvious.

## Common problems

A stale `config.status` after adding a dependency shows up as a configure error. Remove the build directory and try again.

A missing SDK header usually means the Command Line Tools are old. Update them before chasing anything else.

A Wine build can take a long time on a laptop. Use all cores with `make -j$(sysctl -n hw.ncpu)`, which the script already does.

If the launcher cannot find Wine, run `./pion --status`. It prints the candidates it checks and whether each one exists.
