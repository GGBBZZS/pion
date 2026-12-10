# Bundled runtime libraries

The libraries Wine loads at runtime live here, one directory per host
architecture:

- `x86_64` for Intel Macs and for x86_64 Wine running under Rosetta.
- `arm64` for Apple Silicon running a native arm64 Wine.

Each directory holds the Vulkan loader, FreeType and the dependency closure,
plus a `MANIFEST` and version files. `make stage-deps` rebuilds the directory
for the machine it runs on, reading the libraries from MacPorts or Homebrew
once. To stage another architecture, point `PION_DEP_LIB_DIR` at an unpacked
set of libraries and set `PION_STAGE_ARCH`:

```sh
PION_STAGE_ARCH=arm64 PION_DEP_LIB_DIR=/path/to/arm64/lib make stage-deps
```

The launcher selects the directory that matches `uname -m`. A process never
sees a library built for the other CPU, so the two sets stay independent. Keep
them as separate directories rather than merging them with `lipo`. Separate
directories make updates and debugging simpler.
