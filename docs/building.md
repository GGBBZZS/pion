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

This copies the Vulkan loader and FreeType, plus their dependencies, into `runtime/common/lib`. It rewrites every copied dylib to load its neighbors with `@loader_path` and re-signs them ad hoc. The launcher puts that directory first on `DYLD_FALLBACK_LIBRARY_PATH`.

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

Build the two PE architectures with the cross compilers from MacPorts. Building 32-bit PE code on Apple silicon needs the right cross compiler setup and is not wired up yet. The x86_64 path is the one that matches this machine.

Vulkan is the part that fails quietly. `configure` needs the Khronos loader and the MoltenVK headers, or it builds Wine without Vulkan, which leaves DXVK and D3D12 with nothing to talk to. `scripts/build-wine.sh` asks `vulkan_loader_dir()` for the loader, which prefers `runtime/common/lib`, then any host prefix, adds that directory to `LDFLAGS` and passes `--with-vulkan`. Set `VULKAN_LOADER_DIR` or `VULKAN_LIB_DIR` to override it. After configure, `dist/wine-build/include/config.h` should define `SONAME_LIBVULKAN`. If it does not, stop and fix the loader path before waiting through the full build.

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
