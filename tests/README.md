# tests

The benchmark harness looks for `AIO-Graphics-Test-64bit.exe` in this folder by default. `make fetch-tests` downloads both the 64-bit and the 32-bit releases from https://github.com/The412Banner/AIO-Graphics-Test/releases and keeps the exact file names.

The binaries are not tracked by git. They are about 4 MB each, and the release page is a better source than a repository copy.

Run the 32-bit binary through WoW64 with:

```sh
make test-wow64
```

Point `AIO_EXE` at `tests/AIO-Graphics-Test-32bit.exe` to use it with a different renderer.

`smoke-hello.c` is a small console program that prints the architecture it was built for. CI compiles it for x86_64, i386 and arm64 and runs the result through Wine. On an x86_64 runner both x86 builds must print their line. On the stock arm64 runner macOS kills the ad-hoc loader before `wineboot` finishes, so the job reports that and skips the runtime checks until a signed build exists.

```sh
x86_64-w64-mingw32-clang tests/smoke-hello.c -o /tmp/hello.exe
WineD3D_ON=1 ./pion /tmp/hello.exe
```
