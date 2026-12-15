This is a test build. Expect rough edges, and read the limits below before you
install a game.

## Which archive

There are two archives, one per CPU.

- `x86_64` runs on Intel Macs and on Apple Silicon through Rosetta 2. It runs
  32-bit and 64-bit Windows programs. This is the archive most testers want.
- `arm64` runs on Apple Silicon without Rosetta. Wine is arm64 code and FEX
  translates x86_64 and 32-bit x86 programs, so it runs the same games as the
  other archive. Native arm64 Windows programs run as they are.

The arm64 archive needs one extra step before it can start a Windows process.
macOS only grants the low address space and 4K pages Wine asks for to a process
with Apple's cross-architecture entitlement. This build is ad-hoc signed, so
AMFI refuses the entitlement on a stock Mac and the loader is killed at exec.
Testers without a Developer ID profile can allowlist the loader once per boot;
`docs/arm64.md` has the steps. With that done the archive runs x86_64
programs, but 32-bit programs also need the low 4 GB and may still stop early.
The x86_64 archive has no such requirement.

Both archives carry everything they need. Wine, MoltenVK, the Vulkan loader,
FreeType and the renderer DLLs are inside. You do not need MacPorts or Homebrew
on the machine that runs them.

## Running a game

```sh
tar -xzf pion-<version>-<arch>.tar.gz
cd pion-<version>-<arch>
./pion --status
DXVK_SK_ON=1 ./pion /path/to/Game.exe
```

`./pion --status` prints the renderer, the Wine build, the FEX version on arm64
and the runtime libraries it found. Set `WineD3D_ON=1` to use Wine's builtin
Direct3D, `DXVK_SK_ON=1` for DXVK-Sarek on Direct3D 9, 10 and 11, or `DXMT_ON=1`
for DXMT on Direct3D 10 and 11. The arm64 archive defaults to DXMT because
DXVK-Sarek has no arm64 build. The launcher copies the chosen DLLs into the
prefix and records what it touched, so switching back to WineD3D cleans up after
itself.

Check the download first:

```sh
shasum -a 256 -c pion-<version>-<arch>.tar.gz.sha256
```

## What was tested

| Game | Result | Hardware |
| --- | --- | --- |
| ULTRAKILL | 1920x1080 menu through DXVK-Sarek, low idle CPU | Intel UHD 770, Metal 2 |
| Pizza Tower | 1920x1080 through DXVK-Sarek, splash, pause menu and saves work | Intel UHD 770, Metal 2 |
| Half-Life 1 | 32-bit WoW64 program, GoldSrc OpenGL renderer at 640x512 | Intel UHD 770, Metal 2 |
| Slendytubbies 3 | Reaches the Unity splash, then stays black | Intel UHD 770, Metal 2 |
| Megabonk | Starts, then panics the graphics driver | Intel UHD 770, Metal 2 |

The x86_64 archive is tested on games. The arm64 archive is built on an Apple
Silicon runner, where CI checks the loader, the FEX modules and the archive
layout, but the stock runner kills the unsigned loader before it starts a
Windows process. No game has been played on arm64 yet. Treat it as unverified
and report what happens.

## Known limits

- Megabonk reboots this Intel machine through an `AppleIntelTGLGraphics` kernel
  panic. Do not run it without an FPS cap, thread limits and a way to power
  cycle the machine.
- Slendytubbies 3 stalls in `MVKMetalCompiler::compile` on Intel UHD 770.
- DXMT needs Metal 3. On Metal 2 hardware it is staged but untested.
- WineD3D cannot create Direct3D 10 and 11 devices on macOS OpenGL 4.1.
- Direct3D 12 fails on Intel UHD 770 with MoltenVK's `Xe compiler unsupported
  compute state`.
- 64-bit Direct3D 8 is broken. Wine only builds a 32-bit `d3d8.dll`, and
  DXVK-Sarek's 64-bit `d3d8` exits before the first frame.
- `WINEARCH=win32` is not supported on macOS, and 16-bit programs do not run.

## Reporting

Use the issue templates on the repository. The hardware report asks for the Mac
model, the GPU, the macOS build, the renderer and the game. That is enough to
tell a driver bug from a Wine bug.
