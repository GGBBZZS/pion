# DXVK-Sarek on x86_64

`x64` holds the 64-bit PE DLLs. `x32` holds the 32-bit PE DLLs. The launcher copies them into `system32` and `syswow64` when `DXVK_SK_ON=1`.

The set comes from the DXVK-Sarek 1.14.1 release. Keep `VERSION` and `LICENSE` next to the DLL folders so it is obvious what is staged.

Run `scripts/fetch-dxvk-sarek.sh` to replace everything with a clean copy.
