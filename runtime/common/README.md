# Shared runtime

`moltenvk` holds a universal `libMoltenVK.dylib` plus `MoltenVK_icd.json`. The dylib contains x86_64 and arm64 slices, so one copy serves both hosts.

The launcher exports `VK_ICD_FILENAMES` pointing at the manifest. The Khronos Vulkan loader is still a separate requirement. See `docs/graphics.md`.
