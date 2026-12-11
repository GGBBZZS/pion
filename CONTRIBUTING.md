# Contributing

Píon is a small compatibility project, so a useful contribution can be a log, a patch, a game result or a paragraph in the docs. Reports from real machines and real titles matter more than synthetic scores.

Issues can be written in English or Portuguese. Code, comments and documentation stay in English.

## Before you open an issue

Read `docs/building.md`, `docs/graphics.md`, `docs/testing.md` and `docs/hardware.md`. Run `./pion --status` and keep the output. Search the open and closed issues before adding a new one.

Do not attach game files, Steam emulator files or anything you do not have the right to share. A log is enough.

## Reporting a bug

Use the bug report template. It asks for the commit or release, the graphics mode, the executable, the host details and the logs. Include the exact command you ran, including the variables:

```sh
DXVK_SK_ON=1 ./pion "/path/to/Game.exe"
```

Say whether the window opened, the menu rendered, or the game reached gameplay. Those are different results. A black window with a live process is not the same failure as a crash during startup.

If the game is Megabonk, read the warning in `docs/testing.md` before running it again. On the Intel UHD 770 it can panic the graphics driver and reboot the machine.

## Reporting hardware

Use the hardware report template when you have run Píon on a machine that is not in `docs/hardware.md`, or when a row is wrong. The report needs the model, CPU, GPU, macOS version, Metal version, host architecture, `./pion --status` output and the renderers you tried.

A row can say "window only" or "menu only". Do not describe a title as working until it renders something a player can use.

## Patches

Patches that affect shared Wine code belong in `patches/common`. Changes that only make sense for one CPU belong in `patches/x86_64` or `patches/arm64`. Keep the vendor tree pristine. Generate the patch from `vendor/wine`, then reverse the local edit before committing.

Name patches with a numeric prefix and a short description:

```text
0001-winemac-copy-app-icon-entries.patch
```

Patches apply with `patch -p1` from `vendor/wine`, so the paths inside start with `a/dlls/...`, not `a/vendor/wine/dlls/...`.

Every patch needs a reason and a test. Explain which game, driver or build failed before the patch. If it is an upstream backport, link the upstream commit. If it changes the Wine build, run the dry run and rebuild the affected module:

```sh
scripts/apply-patches.sh --dry-run
make patches
make build-wine
```

## Code and prose

Shell scripts use `set -euo pipefail`, quote variables and source `scripts/common.sh` for shared paths. C follows the style of the surrounding Wine code. Keep error messages direct and actionable.

Documentation uses plain English with short paragraphs. Avoid em dashes, emojis and marketing language. Name the machine, the backend and the test result instead of saying that something "works well".

## Testing

Run the smallest test that covers the change.

```sh
make check
./pion --status
```

For renderer changes, run the AIO test for the affected backend:

```sh
make test-wined3d
make test-dxvk
make test-dxmt
```

For 32-bit changes, run the WoW64 path:

```sh
make test-wow64
```

For a game fix, name the title and record what became visible: the window, the menu or a level. If the fix only removes a warning, say so.

## Commits and pull requests

Write the subject in the imperative, for example "Fix Unity app icon corruption in winemac.drv". Keep the body about why the change is needed and what was tested. Small pull requests are easier to review.

Do not commit `dist`, `.cache`, Wine prefixes, `.DS_Store`, generated test binaries or game files. If a change touches a patch, say whether the Wine tree was clean before you applied it.

Open the pull request against `main`. Describe the machine, the graphics mode and the result. If the change is hardware specific, link the hardware report.

## License

The scripts and original code are MIT. Vendored pieces keep their own licenses. By contributing, you agree that your changes can be distributed under the same terms.
