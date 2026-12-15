# arm64 patches

Apple silicon only work goes here. Code signing, ARM64EC plumbing and
architecture specific build fixes all fit.

## 0001-wine.inf-use-fex-emulators.patch

Wine's arm64 template points `Wow64\amd64` at `xtajit64.dll` and
`Wow64\x86` at `xtajit.dll`. Those are Windows names for Microsoft's own x86
emulators, and Wine ships neither. The patch points the keys at FEX's
`libarm64ecfex.dll` and `libwow64fex.dll`, which `make build-fex` stages under
`runtime/arm64/fex` and `./pion` copies into the prefix. Without it an arm64
Wine has no way to load an x86 or x86_64 program.
