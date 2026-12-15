/* Small console program used by the CI smoke test. It prints the build
 * architecture and a fixed line, so a run proves that the loader, the prefix
 * and the CPU translator all reached the program. */

#include <stdio.h>
#include <string.h>

int main(int argc, char **argv)
{
    const char *arch =
#if defined(_M_ARM64EC)
        "arm64ec";
#elif defined(_M_ARM64)
        "arm64";
#elif defined(_M_X64)
        "x86_64";
#elif defined(_M_IX86)
        "i386";
#else
        "unknown";
#endif
    int i;

    printf("pion smoke test: %s\n", arch);
    for (i = 1; i < argc; i++) printf("arg %d: %s\n", i, argv[i]);
    if (strcmp(arch, "unknown") == 0) return 1;
    return 0;
}
