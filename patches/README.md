# Patches

Plain unified diffs go here. `scripts/apply-patches.sh` applies `patches/common` first, then `patches/<arch>`, and runs `patch -p1` inside `vendor/wine`.

Name files with a numeric prefix so the order never depends on locale quirks:

```text
0001-some-fix.patch
0002-another-fix.patch
```

Keep one logical change per file. Write the patch against Wine 12.0-rc1 and mention the upstream bug or commit in the header when there is one.

There are no patches yet. The directories are ready.

```sh
make patches
scripts/apply-patches.sh --dry-run
scripts/apply-patches.sh --list
scripts/apply-patches.sh --reverse
```
