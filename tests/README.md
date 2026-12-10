# tests

The benchmark harness looks for `AIO-Graphics-Test-64bit.exe` in this folder by default. `make fetch-tests` downloads both the 64-bit and the 32-bit releases from https://github.com/The412Banner/AIO-Graphics-Test/releases and keeps the exact file names.

The binaries are not tracked by git. They are about 4 MB each, and the release page is a better source than a repository copy.

Run the 32-bit binary through WoW64 with:

```sh
make test-wow64
```

Point `AIO_EXE` at `tests/AIO-Graphics-Test-32bit.exe` to use it with a different renderer.
