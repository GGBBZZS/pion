SHELL := /bin/bash
ROOT := $(CURDIR)

.PHONY: help fetch fetch-tests fetch-wine fetch-dxvk-sarek fetch-dxmt fetch-fex fetch-moltenvk stage-deps patches build-wine build-fex status check test-wined3d test-dxvk test-dxmt test-wow64 clean distclean

help:
	@printf 'Píon\n\n'
	@printf '  make fetch             download Wine, DXVK-Sarek, DXMT and MoltenVK\n'
	@printf '  make fetch-tests       download the 32-bit and 64-bit AIO test binaries\n'
	@printf '  make fetch-wine        download Wine source only\n'
	@printf '  make fetch-dxvk-sarek  download DXVK-Sarek DLLs and source\n'
	@printf '  make fetch-dxmt        download DXMT DLLs and winemetal\n'
	@printf '  make fetch-fex         download the FEX source for the arm64 emulator\n'
	@printf '  make fetch-moltenvk    download MoltenVK only\n'
	@printf '  make stage-deps        bundle Vulkan loader and FreeType for this architecture\n'
	@printf '  make patches           apply patches/common then patches/<arch>\n'
	@printf '  make build-wine        configure and build Wine into dist/wine\n'
	@printf '  make build-fex         build the FEX emulator DLLs into runtime/arm64/fex\n'
	@printf '  make status            show what the launcher sees\n'
	@printf '  make check             check dependencies and staged sources\n'
	@printf '  make test-wined3d      run the short AIO test set with WineD3D\n'
	@printf '  make test-dxvk         run the short AIO test set with DXVK-Sarek\n'
	@printf '  make test-dxmt         run the short AIO test set with DXMT\n'
	@printf '  make test-wow64        run the 32-bit AIO test through WoW64\n'
	@printf '  make clean             remove the Wine build directory\n'
	@printf '  make distclean         remove build output in dist\n'

fetch: fetch-wine fetch-dxvk-sarek fetch-dxmt fetch-moltenvk

# Only the arm64 build loads FEX, and the source tree is a few hundred MB. Fetch
# it by default on the machines that will build it.
ifneq (,$(filter arm64 aarch64,$(shell uname -m)))
fetch: fetch-fex
endif

fetch-tests:
	@scripts/fetch-tests.sh

fetch-wine:
	@scripts/fetch-wine.sh

fetch-dxvk-sarek:
	@scripts/fetch-dxvk-sarek.sh

fetch-dxmt:
	@scripts/fetch-dxmt.sh

fetch-fex:
	@scripts/fetch-fex.sh

fetch-moltenvk:
	@scripts/fetch-moltenvk.sh

stage-deps:
	@scripts/stage-runtime-deps.sh

patches:
	@scripts/apply-patches.sh

build-wine:
	@scripts/build-wine.sh

build-fex: fetch-fex
	@scripts/build-fex.sh

status:
	@./pion --status

check:
	@./configure.sh

test-wined3d:
	@scripts/run-graphics-tests.sh wined3d

test-dxvk:
	@scripts/run-graphics-tests.sh dxvk-sarek

test-dxmt:
	@scripts/run-graphics-tests.sh dxmt

test-wow64:
	@scripts/fetch-tests.sh
	@AIO_EXE="$(ROOT)/tests/AIO-Graphics-Test-32bit.exe" \
		BENCH_SECONDS="$${BENCH_SECONDS:-5}" \
		AUTOCLOSE_SECONDS="$${AUTOCLOSE_SECONDS:-3}" \
		scripts/run-graphics-tests.sh wined3d vk dx9

clean:
	rm -rf dist/wine-build dist/fex-build

distclean: clean
	rm -rf dist
