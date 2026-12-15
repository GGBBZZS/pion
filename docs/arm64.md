# Running Windows programs on Apple Silicon

The arm64 archive runs on Apple Silicon and does not need Rosetta. Wine itself
is arm64 code, and FEX translates the x86_64 or 32-bit x86 instructions of the
Windows program. The same archive runs native arm64 Windows programs without
translation.

The pieces are:

| File | Role |
| --- | --- |
| `dist/wine/lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine` | The arm64 loader |
| `runtime/arm64/fex/libarm64ecfex.dll` | x86_64 translator, loaded for 64-bit x86 programs |
| `runtime/arm64/fex/libwow64fex.dll` | 32-bit x86 translator, loaded through WoW64 |
| `runtime/arm64/dxmt` | Direct3D 10 and 11 on Metal |

Wine reads the two emulator names from
`HKLM\Software\Microsoft\Wow64\amd64` and `HKLM\Software\Microsoft\Wow64\x86`.
The `wine.inf` patch in `patches/arm64` points new prefixes at the FEX DLLs, and
`./pion` copies them into `system32` and fixes the keys in prefixes created
before the patch.

## The entitlement problem

Wine's arm64 loader asks macOS for 4K pages and a page-zero area that leaves
the low 4 GB free. That is what the Windows ABI expects, and FEX needs it for
32-bit programs and for `KUSER_SHARED_DATA` at `0x7ffe0000`. macOS grants those
two things only to a process signed with
`com.apple.developer.cross-architecture-support`, and AMFI refuses that
entitlement in an ad-hoc signature on a stock Mac. The symptom is

```text
Killed: 9
```

and exit status 137. `./dist/wine/bin/wine --version` still works, because that
path exits before the loader starts a Windows process.

There are two supported ways around it.

### 1. Sign with a development profile

A real signature can carry the entitlement, and then any Mac runs the archive
without changes to SIP. There are two entitlement names. The plain
`com.apple.developer.cross-architecture-support` comes with a paid Apple
Developer account. Wine's mailing list says the
`com.apple.developer.cross-architecture-support-unmanaged` variant is available
to free accounts, so it is worth checking whether your account offers the
Cross-architecture Compatibility Framework capability before paying.

Wine's own build signs with the plain key. To use the free key, write a small
plist and sign the loader again after the build:

```sh
cat > signing/unmanaged.entitlements <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.developer.cross-architecture-support-unmanaged</key><true/>
</dict></plist>
EOF

CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" \
PROVISIONING_PROFILE="$PWD/signing/pion.provisionprofile" \
PION_ENTITLEMENTS_FILE="$PWD/signing/unmanaged.entitlements" \
make build-wine
```

For the paid key, leave `PION_ENTITLEMENTS_FILE` out and set only
`CODESIGN_IDENTITY` and `PROVISIONING_PROFILE`. In both cases the profile is
copied to
`dist/wine/lib/wine/aarch64-unix/wine.app/Contents/embedded.provisionprofile`
and the build signs the bundle with it. The App ID in the portal must have the
Cross-architecture Compatibility Framework capability enabled, or AMFI will
refuse the entitlement even though the signature is valid.

### 2. Allowlist the ad-hoc loader

This is the route for testers without any developer account. It changes SIP once
and has to be repeated after every reboot.

1. Boot into Recovery, open Terminal, run `csrutil enable --without debug`, and
   reboot. This is weaker than `csrutil disable`, but it is still a change to
   the machine's security settings. Undo it later with `csrutil enable`.
2. Build and install [amfi-allow](https://github.com/Lakr233/amfi-allow), which
   is MIT licensed and a single C file:

   ```sh
   git clone https://github.com/Lakr233/amfi-allow
   make -C amfi-allow
   sudo amfi-allow/amfi-allow allow \
     "$PWD/dist/wine/lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine"
   ```

   The allowlist lives in `amfid` memory, so step 2 runs again after a reboot.
   The entry is keyed by the loader's code hash, so it also has to run again
   after a rebuild.

The same two steps are what 32-bit programs need beyond 64-bit ones. Their
address space lives below 4 GB, and macOS only lets a process map there when the
entitlement is in effect. A 64-bit x86 program can still start on a 16K page
process without the low range, so if `hello-x86_64.exe` runs and `hello-i386.exe`
does not, the entitlement is the missing piece. This build has not been tested on
a stock Mac yet; report which of the two runs reached the program.

## Checking what you have

```sh
./pion --status
```

prints a line like

```text
x86 support:   FEX 2612.1 (8d41b19f)
```

when the emulator DLLs are staged. If the line says `FEX is not built`, run
`make build-fex` before `make build-wine`, and package again.

To confirm that a program really crossed FEX, run the smoke test:

```sh
x86_64-w64-mingw32-clang tests/smoke-hello.c -o /tmp/hello.exe
WineD3D_ON=1 ./pion /tmp/hello.exe
```

It prints `pion smoke test: x86_64`. A native arm64 build prints `arm64`.

## Build notes

`make build-fex` checks out the pinned commit, builds `libarm64ecfex.dll` and
`libwow64fex.dll` with llvm-mingw, and installs them into `runtime/arm64/fex`.
The DLLs are Windows PE files, so this runs on Intel or Apple Silicon as long as
`arm64ec-w64-mingw32-clang` and `aarch64-w64-mingw32-clang` are on `PATH`.
llvm-mingw is the only ready-made toolchain that covers both.

`make build-wine` then uses `--enable-archs=aarch64,arm64ec,i386`. Wine adds
`x86_64` on its own because ARM64EC modules link against x86_64 modules, and it
builds the aarch64 set as ARM64X images that serve both native and emulated
processes. Four PE trees make the arm64 build noticeably longer than the old
aarch64-only one.

## Known limits

- Rosetta is not involved, so the macOS 28 cutoff does not apply to this path.
  The x86_64 archive still uses Rosetta and remains available as a fallback.
- The entitlement path is not optional. Expect `Killed: 9` on a stock Mac until
  either the profile or the allowlist is in place.
- DXVK-Sarek has no arm64 build. The arm64 archive uses DXMT for Direct3D 10 and
  11 and WineD3D for older versions.
- FEX is still a translator. A game that works under Rosetta may behave
  differently here, and performance will not be identical.
