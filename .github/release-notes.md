This is a test build. Expect rough edges, and read the limits below before you
install a game.

## Which archive

There are two archives, one per CPU.

- `x86_64` runs on Intel Macs and on Apple Silicon through Rosetta 2. It runs
  32-bit and 64-bit Windows programs. This is the archive most testers want.
- `arm64` runs on Apple Silicon. It runs arm64 Windows programs with WineD3D or
  DXMT. It cannot run x86 or x86_64 Windows programs, because Wine has no CPU
  translation layer of its own.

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

`./pion --status` prints the renderer, the Wine build and the runtime libraries
it found. Set `WineD3D_ON=1` to use Wine's builtin Direct3D, `DXVK_SK_ON=1` for
DXVK-Sarek on Direct3D 9, 10 and 11, or `DXMT_ON=1` for DXMT on Direct3D 10 and
11. The launcher copies the chosen DLLs into the prefix and records what it
touched, so switching back to WineD3D cleans up after itself.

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

The `x86_64` archive is the one that was tested. The `arm64` archive is built on
an Apple Silicon runner in CI and has not been run on a game yet. Treat it as
unverified.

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
