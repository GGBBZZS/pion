# Third party

This tree vendors several projects. They keep their own licenses and copyrights. The MIT license in `LICENSE` covers the original scripts and docs in this repository only.

| Project | Version | License | Source |
| --- | --- | --- | --- |
| Wine | 12.0-rc1 | LGPL-2.1-or-later | https://gitlab.winehq.org/wine/wine |
| DXVK-Sarek | 1.14.1 | Zlib | https://github.com/pythonlover02/dxvk-sarek |
| MoltenVK | 1.4.2 | Apache-2.0 | https://github.com/KhronosGroup/MoltenVK |
| Vulkan loader | bundled | Apache-2.0 | https://github.com/KhronosGroup/Vulkan-Loader |
| FreeType | bundled | FTL or GPL-2.0 | https://gitlab.freedesktop.org/freetype/freetype |
| DXMT | 0.81 | LGPL-2.1 | https://github.com/3Shain/dxmt |
| FEX | 2612.1 | MIT | https://github.com/FEX-Emu/FEX |

The DXVK-Sarek license text is staged at `runtime/x86_64/dxvk-sarek/LICENSE`. MoltenVK ships its license inside `vendor/moltenvk/LICENSE`. `make fetch-dxmt` downloads the DXMT license next to the staged binaries. `make build-fex` copies FEX's MIT license to `runtime/arm64/fex/LICENSE`. The bundled runtime libraries in `runtime/common/lib/<arch>` keep the licenses of their upstream projects; check the package they came from before redistributing a bundle. Wine keeps its license files inside `vendor/wine`.

Do not redistribute a built bundle without carrying those notices along.
