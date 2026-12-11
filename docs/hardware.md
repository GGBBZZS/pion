# Hardware matrix

This page records machines that have actually run Píon. A row is evidence, not a promise of support. Missing combinations are open slots, not failures.

## Confirmed machines

| Machine | CPU | GPU | macOS | Metal | Host | Wine | Renderers | Result |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| MacPro7,1 | Intel Core i7-12700, 20 threads, 16 GB | Intel UHD Graphics 770 (0x4680), 1536 MB | 26.7.3 (25G342) | 2 | x86_64 | 12.0-rc1, WoW64 i386+x86_64 | WineD3D, DXVK-Sarek | Works with the limits below. DXMT is staged but was not validated. |

The AMD PCIe device in this machine has no kernel extension loaded, so every result above uses the Intel UHD 770.

## Backend results

| Renderer | Result | Notes |
| --- | --- | --- |
| MoltenVK 1.4.2 | Vulkan works, 64-bit and 32-bit | The AIO test reaches about 505 FPS in 64-bit and 414 FPS in the 32-bit WineD3D run. |
| WineD3D | D3D7 and D3D9 work. D3D8, D3D10, D3D11 and D3D12 fail. | macOS exposes OpenGL 4.1, while WineD3D needs 4.3 for the D3D10 and D3D11 feature levels. |
| DXVK-Sarek 1.14.1 | D3D9, D3D10 and D3D11 work, 64-bit and 32-bit. 64-bit D3D8 and D3D12 fail. | The 64-bit `d3d8` wrapper exits before the first frame. D3D12 dies in MoltenVK's Metal compiler. |
| DXMT 0.81 | Not validated | DXMT needs Metal 3 and a 64-bit game. This machine reports Metal 2. |

The full AIO table, including the 32-bit WoW64 rows, is in `docs/testing.md`.

## Known limits

- Direct3D 10 and 11 cannot use WineD3D on this machine. DXVK-Sarek is the only working path for those feature levels.
- Direct3D 12 fails in MoltenVK's Metal compiler with `Xe compiler unsupported compute state`.
- DXMT cannot be tested on a Metal 2 GPU. The staged files are ready for a Metal 3 machine.
- Slendytubbies 3 creates a D3D11 swapchain but blocks inside MoltenVK's Metal shader compiler before the first usable frame.
- Megabonk can panic `AppleIntelTGLGraphics` with `submitToRing: Work queue failure detected`. The failure reboots the machine, and DXVK thread limits do not prevent it.

## Open slots

These combinations have no confirmed row yet.

| Host | Renderers | Why it matters | Status |
| --- | --- | --- | --- |
| Apple Silicon, native arm64 | WineD3D, DXMT | Runs arm64 Windows programs without Rosetta. | Untested |
| Apple Silicon, x86_64 under Rosetta | WineD3D, DXVK-Sarek | Most Windows games are x86 or x86_64. | Untested |
| Intel Mac with an AMD GPU | WineD3D, DXVK-Sarek, DXMT | A Metal 3 path for DXMT and a different driver for DXVK. | Untested |
| Any Metal 3 machine | DXMT | Direct Metal translation without Vulkan. | Untested |

## Adding a row

Gather the machine details first:

```sh
sw_vers
uname -m
system_profiler SPHardwareDataType SPDisplaysDataType
./pion --status
```

Then run the tests for the renderers you want to claim:

```sh
make test-wined3d
make test-dxvk
make test-dxmt
make test-wow64
```

Open a hardware report issue or send a pull request that edits the table. Include the exact results, not only the model. Use "window only", "menu only" or "gameplay" so the row does not overstate what happened.

The game list is in `README.md`. The Unity and driver notes are in `docs/testing.md` and `docs/graphics.md`.
