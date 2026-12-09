SHELL := /bin/bash
ROOT := $(CURDIR)

.PHONY: help fetch fetch-wine fetch-dxvk-sarek fetch-dxmt fetch-moltenvk stage-deps patches build-wine status check test-wined3d test-dxvk test-dxmt clean distclean

help:
	@printf 'Píon\n\n'
	@printf '  make fetch             download Wine, DXVK-Sarek, DXMT and MoltenVK\n'
	@printf '  make fetch-wine        download Wine source only\n'
	@printf '  make fetch-dxvk-sarek  download DXVK-Sarek DLLs and source\n'
	@printf '  make fetch-dxmt        download DXMT DLLs and winemetal\n'
	@printf '  make fetch-moltenvk    download MoltenVK only\n'
	@printf '  make stage-deps        bundle Vulkan loader and FreeType into runtime\n'
	@printf '  make patches           apply patches/common then patches/<arch>\n'
	@printf '  make build-wine        configure and build Wine into dist/wine\n'
	@printf '  make status            show what the launcher sees\n'
	@printf '  make check             check dependencies and staged sources\n'
	@printf '  make test-wined3d      run the short AIO test set with WineD3D\n'
	@printf '  make test-dxvk         run the short AIO test set with DXVK-Sarek\n'
	@printf '  make test-dxmt         run the short AIO test set with DXMT\n'
	@printf '  make clean             remove the Wine build directory\n'
	@printf '  make distclean         remove builds, vendor sources and runtime DLLs\n'

fetch: fetch-wine fetch-dxvk-sarek fetch-dxmt fetch-moltenvk

fetch-wine:
	@scripts/fetch-wine.sh

fetch-dxvk-sarek:
	@scripts/fetch-dxvk-sarek.sh

fetch-dxmt:
	@scripts/fetch-dxmt.sh

fetch-moltenvk:
	@scripts/fetch-moltenvk.sh

stage-deps:
	@scripts/stage-runtime-deps.sh

patches:
	@scripts/apply-patches.sh

build-wine:
	@scripts/build-wine.sh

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

clean:
	rm -rf dist/wine-build

distclean: clean
	rm -rf .cache vendor/wine vendor/dxvk-sarek vendor/moltenvk
	rm -rf runtime/x86_64/dxvk-sarek runtime/arm64/dxvk-sarek runtime/common/moltenvk
	rm -rf runtime/x86_64/dxmt runtime/arm64/dxmt
	rm -rf runtime/common/lib
