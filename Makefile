# Force bash as shell for PIPESTATUS support
SHELL := /bin/bash

IMAGE_NAME = owrt-builder
CONTAINER_NAME = owrt-builder
WORKDIR = $(CURDIR)/vendor/openwrt
AWGDIR = $(CURDIR)/vendor/amneziawg
ZAPRETDIR = $(CURDIR)/vendor/zapret
ARGONDIR = $(CURDIR)/vendor/luci-theme-argon
PATCHDIR = $(CURDIR)/patches
CONFIGDIR = $(CURDIR)/configs
OUTPUTDIR = $(CURDIR)/output
LOGDIR = $(CURDIR)/logs
NOW := $(shell date +%s)
VERSION_DATE="250511"
VERSION_BUILD="r$(echo 71874 | cut -c1-2)"
VERSION="${VERSION_DATE}-${VERSION_BUILD}"

# Feeds and config behavior controls
# FEEDS=1       - update/install feeds in compile target (default)
# PRESERVE_CONFIG=1 - preserve .config choices across feeds refresh using diffconfig (default)
FEEDS ?= 1
PRESERVE_CONFIG ?= 1

# Verbose mode (set VERBOSE=1 for detailed output)
VERBOSE ?= 0
MAKE_VERBOSE = $(if $(filter 1,$(VERBOSE)),V=s,)
BUILD_LOG = $(LOGDIR)/build-$(shell date +%Y%m%d-%H%M%S).log

# Device configuration (can be overridden: make run DEVICE=uboost-3000)
DEVICE ?=
ifneq ($(DEVICE),)
  CONFIG_FILE = $(CONFIGDIR)/config-$(DEVICE)
else
  CONFIG_FILE = .config
endif

# Logging helpers
define log_step
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] ===> $(1)" | tee -a $(BUILD_LOG)
endef

define log_info
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      $(1)" | tee -a $(BUILD_LOG)
endef

define log_done
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      ✓ $(1)" | tee -a $(BUILD_LOG)
endef

.PHONY: build run compile shell clean clean-submodule clean-output uboost-1800 uboost-3000 help

help:
	@echo "OpenWRT Build System"
	@echo ""
	@echo "Available targets:"
	@echo "  make build            - Build Docker image"
	@echo "  make run              - Prepare env and open interactive container shell"
	@echo "  make compile          - Build OpenWRT (non-interactive)"
	@echo "                         Vars: FEEDS=0 skip feeds; PRESERVE_CONFIG=0 disable seed-restore"
	@echo "  make shell            - Start bare interactive shell in container"
	@echo "  make clean            - Remove Docker image"
	@echo "  make clean-submodule  - Reset OpenWRT submodule to clean state"
	@echo "  make clean-output     - Remove build artifacts from output directory"
	@echo ""
	@echo "Device-specific builds:"
	@echo "  make uboost-1800      - Build for Uboost 1800"
	@echo "  make uboost-3000      - Build for Uboost 3000"
	@echo ""
	@echo "Custom device:"
	@echo "  make run DEVICE=<name>    - Prepare and open shell with configs/config-<name>"
	@echo "  make compile DEVICE=<name> - Build with configs/config-<name>"
	@echo ""
	@echo "Verbose mode:"
	@echo "  make compile VERBOSE=1 - Build with detailed logging (OpenWRT V=s mode)"
	@echo "  Build logs saved to:   $(LOGDIR)/"
	@echo ""
	@echo "Available configs:"
	@ls -1 $(CONFIGDIR)/config-* 2>/dev/null | sed 's|$(CONFIGDIR)/config-|  - |' || echo "  No configs found"
	@echo ""
	@echo "Build artifacts are saved to: $(OUTPUTDIR)/"

build:
	docker build -t $(IMAGE_NAME) .

run:
	@mkdir -p $(LOGDIR)
	$(call log_step,Preparing OpenWRT tree for interactive shell)
	$(call log_info,Config file: $(CONFIG_FILE))
	$(call log_info,Device: $(if $(DEVICE),$(DEVICE),default))
	$(call log_info,Build log: $(BUILD_LOG))
	@if [ ! -f "$(CONFIG_FILE)" ]; then \
		echo "Error: Config file $(CONFIG_FILE) not found!" | tee -a $(BUILD_LOG); \
		exit 1; \
	fi
	$(call log_step,Step 1/6: Validating configuration)
	$(call log_done,Config file exists and is readable)
	$(call log_step,Step 2/6: Resetting OpenWRT submodule to clean state)
	@cd $(WORKDIR) && rm -rf bin/ build_dir/ staging_dir/ tmp/ 2>&1 | tee -a $(BUILD_LOG)
	@cd $(WORKDIR) && git clean -fdx 2>&1 | tee -a $(BUILD_LOG) && git reset --hard HEAD 2>&1 | tee -a $(BUILD_LOG)
	$(call log_done,Submodule reset complete)
	$(call log_step,Step 3/6: Copying device tree files)
	@find $(PATCHDIR) -name "*.dts" -o -name "*.dtsi" | while read dts; do \
		cp -v "$$dts" $(WORKDIR)/target/linux/mediatek/dts/ 2>&1 | tee -a $(BUILD_LOG); \
	done
	$(call log_done,Copied $$(find $(PATCHDIR) -name '*.dts' -o -name '*.dtsi' | wc -l) DTS files)
	$(call log_step,Step 4/6: Applying patches)
	@PATCH_COUNT=0; PATCH_SUCCESS=0; PATCH_FAILED=0; \
	for patch in $(PATCHDIR)/**/*.patch; do \
		if [ -f "$$patch" ]; then \
			echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      Applying $$(basename $$patch)..." | tee -a $(BUILD_LOG); \
			if cd $(WORKDIR) && patch -p1 < "$$patch" 2>&1 | tee -a $(BUILD_LOG); then \
				PATCH_SUCCESS=$$((PATCH_SUCCESS + 1)); \
			else \
				PATCH_FAILED=$$((PATCH_FAILED + 1)); \
			fi; \
			PATCH_COUNT=$$((PATCH_COUNT + 1)); \
		fi; \
	done; \
	echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      ✓ Patches applied: $$PATCH_COUNT total, $$PATCH_SUCCESS succeeded, $$PATCH_FAILED failed" | tee -a $(BUILD_LOG)
	@echo "" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] ============================================" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] IMPORTANT: Copy config AFTER all packages!" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] 1. ./scripts/feeds update -a" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] 2. ./scripts/feeds install -a" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] 3. cp -r /tmp/argon /vendor/package/luci-theme-argon" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] 4. cp -r /tmp/amneziawg /vendor/package/amneziawg" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] 5. cp -r /tmp/zapret/docs/compile/openwrt/package/zapret /vendor/package/" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] 6. rsync -av /tmp/files/ /vendor/" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] 7. cp /tmp/device.config /vendor/.config" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] 8. make defconfig" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] ============================================" | tee -a $(BUILD_LOG)
	@echo "" | tee -a $(BUILD_LOG)
	@echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] ===> Launching interactive container shell" | tee -a $(BUILD_LOG)
	@docker run -it --rm \
		--name $(CONTAINER_NAME) \
		--user $(shell id -u):$(shell id -g) \
		-e FORCE_UNSAFE_CONFIGURE=1 \
		-e REVISION=custom \
		-e SOURCE_DATE_EPOCH=$(NOW) \
		-e VERSION=$(VERSION) \
		-v $(WORKDIR):/vendor \
		-v $(CONFIG_FILE):/tmp/device.config:ro \
		-v $(ARGONDIR):/tmp/argon:ro \
		-v $(AWGDIR):/tmp/amneziawg:ro \
		-v $(ZAPRETDIR):/tmp/zapret:ro \
		-v $(CURDIR)/files:/tmp/files:ro \
		$(IMAGE_NAME) bash -l

compile:
	@mkdir -p $(LOGDIR)
	$(call log_step,Starting OpenWRT build)
	$(call log_info,Config file: $(CONFIG_FILE))
	$(call log_info,Device: $(if $(DEVICE),$(DEVICE),default))
	$(call log_info,Verbose mode: $(if $(filter 1,$(VERBOSE)),ENABLED (V=s),DISABLED))
	$(call log_info,Build log: $(BUILD_LOG))
	@if [ ! -f "$(CONFIG_FILE)" ]; then \
		echo "Error: Config file $(CONFIG_FILE) not found!" | tee -a $(BUILD_LOG); \
		exit 1; \
	fi
	$(call log_step,Step 1/7: Validating configuration)
	$(call log_done,Config file exists and is readable)
	$(call log_step,Step 2/7: Clean previous build artifacts (incremental build))
	@cd $(WORKDIR) && rm -rf bin .config .config.old feeds/*/tmp feeds/*/.packageinfo feeds/*.index package/feeds 2>&1 | tee -a $(BUILD_LOG)
	@cd $(WORKDIR) && git reset --hard HEAD 2>&1 | tee -a $(BUILD_LOG)
	$(call log_done,Cleanup complete - keeping toolchain and dependencies for faster rebuild)
	$(call log_step,Step 3/7: Copying device tree files)
	@find $(PATCHDIR) -name "*.dts" -o -name "*.dtsi" | while read dts; do \
		cp -v "$$dts" $(WORKDIR)/target/linux/mediatek/dts/ 2>&1 | tee -a $(BUILD_LOG); \
	done
	$(call log_done,Copied $$(find $(PATCHDIR) -name '*.dts' -o -name '*.dtsi' | wc -l) DTS files)
	$(call log_step,Step 4/7: Applying patches)
	@PATCH_COUNT=0; PATCH_SUCCESS=0; PATCH_FAILED=0; \
	for patch in $(PATCHDIR)/**/*.patch; do \
		if [ -f "$$patch" ]; then \
			echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      Applying $$(basename $$patch)..." | tee -a $(BUILD_LOG); \
			if cd $(WORKDIR) && patch -p1 < "$$patch" 2>&1 | tee -a $(BUILD_LOG); then \
				PATCH_SUCCESS=$$((PATCH_SUCCESS + 1)); \
			else \
				PATCH_FAILED=$$((PATCH_FAILED + 1)); \
			fi; \
			PATCH_COUNT=$$((PATCH_COUNT + 1)); \
		fi; \
	done; \
	echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      ✓ Patches applied: $$PATCH_COUNT total, $$PATCH_SUCCESS succeeded, $$PATCH_FAILED failed" | tee -a $(BUILD_LOG)
	$(call log_step,Step 5/7: Running Docker build)
	$(call log_info,Starting containerized OpenWRT build (this may take a while)...)
	@set -o pipefail; docker run --rm \
        --name $(CONTAINER_NAME) \
        --user $(shell id -u):$(shell id -g) \
        -e FORCE_UNSAFE_CONFIGURE=1 \
        -e REVISION=custom \
        -e SOURCE_DATE_EPOCH=$(NOW) \
        -e VERSION=$(VERSION) \
        -e TERM=xterm-256color \
        -v $(WORKDIR):/vendor \
        -v $(CONFIG_FILE):/tmp/device.config:ro \
        -v $(ARGONDIR):/tmp/argon:ro \
        -v $(AWGDIR):/tmp/amneziawg:ro \
        -v $(ZAPRETDIR):/tmp/zapret:ro \
        -v $(CURDIR)/files:/tmp/files:ro \
        -v $(PATCHDIR)/luci:/tmp/luci-overlay:ro \
		$(IMAGE_NAME) \
        bash -c "set -e -o pipefail; \
            cd /vendor; \
            if [ '$(FEEDS)' = '1' ]; then \
              echo '[Build] Updating package feeds...' && ./scripts/feeds update -a; \
              echo '[Build] Installing package feeds...' && ./scripts/feeds install -a; \
              echo '[Build] Integrating Argon theme...' && rm -rf /vendor/package/luci-theme-argon && cp -r /tmp/argon /vendor/package/luci-theme-argon; \
              echo '[Build] Integrating AmneziaWG package...' && cp -r /tmp/amneziawg /vendor/package/amneziawg; \
              echo '[Build] Integrating custom files overlay...' && rsync -av /tmp/files/ /vendor/; \
              echo '[Build] Integrating Zapret package...' && \
                cp -r /tmp/zapret/docs/compile/openwrt/package/zapret /vendor/package/ && \
                cp -r /tmp/zapret/nfq/* /vendor/package/zapret/nfqws/ && \
                cp -r /tmp/zapret/tpws /vendor/package/zapret/tpws/ && \
                cp -r /tmp/zapret/mdig /vendor/package/zapret/mdig/ && \
                cp -r /tmp/zapret/ip2net /vendor/package/zapret/ip2net/; \
              echo '[Build] Copying device configuration (after all packages)...' && cp /tmp/device.config /vendor/.config; \
              echo '[Build] Reconciling configuration with new packages (make defconfig)...' && make defconfig; \
            else \
              echo '[Build] Skipping feeds update/install as requested (FEEDS=0)'; \
              echo '[Build] Copying device configuration...' && cp /tmp/device.config /vendor/.config; \
              echo '[Build] Regenerating default config (defconfig)...' && make defconfig; \
            fi; \
            if [ -d /tmp/luci-overlay ]; then \
              echo '[Build] Applying LuCI customizations...' && rsync -av /tmp/luci-overlay/ /vendor/feeds/luci/modules/; \
            fi; \
            echo '[Build] Starting compilation (parallel jobs: $$(nproc), verbose: $(VERBOSE))...' && \
            env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL make $(MAKE_VERBOSE) -j$$(nproc)" \
        2>&1 | tee -a $(BUILD_LOG); \
	if [ $${PIPESTATUS[0]} -ne 0 ]; then \
		echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] ===> Docker build FAILED - check $(BUILD_LOG) for details" | tee -a $(BUILD_LOG); \
		exit 1; \
	fi
	$(call log_done,Docker build completed successfully)
	$(call log_step,Step 7/7: Copying build artifacts)
	@mkdir -p $(OUTPUTDIR)
	@if [ -d "$(WORKDIR)/bin/targets" ]; then \
		echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      Copying firmware images and packages..." | tee -a $(BUILD_LOG); \
		rsync -av --delete $(WORKDIR)/bin/targets/ $(OUTPUTDIR)/ 2>&1 | tee -a $(BUILD_LOG) | tail -5; \
		echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      ✓ Build artifacts copied to $(OUTPUTDIR)/" | tee -a $(BUILD_LOG); \
		echo "" | tee -a $(BUILD_LOG); \
		echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      Firmware images built:" | tee -a $(BUILD_LOG); \
		find $(OUTPUTDIR) -name "*.bin" -exec ls -lh {} \; 2>&1 | tee -a $(BUILD_LOG); \
		echo "" | tee -a $(BUILD_LOG); \
	else \
		echo "[$(shell date '+%Y-%m-%d %H:%M:%S')]      WARNING: No build artifacts found in $(WORKDIR)/bin/targets" | tee -a $(BUILD_LOG); \
	fi
	$(call log_info,Cleaning up temporary files from submodule)
	@cd $(WORKDIR) && git clean -fd 2>&1 | tee -a $(BUILD_LOG) > /dev/null
	$(call log_step,BUILD COMPLETE!)
	$(call log_info,Total build log saved to: $(BUILD_LOG))
	$(call log_info,Firmware images location: $(OUTPUTDIR)/)

shell:
	@echo "Resetting OpenWRT submodule to clean state..."
	cd $(WORKDIR) && rm -rf bin/ build_dir/ staging_dir/ tmp/
	cd $(WORKDIR) && git clean -fdx && git reset --hard HEAD
	@echo "Copying DTS files..."
	@find $(PATCHDIR) -name "*.dts" -o -name "*.dtsi" | while read dts; do \
		cp -v "$$dts" $(WORKDIR)/target/linux/mediatek/dts/; \
	done
	@echo "Applying patches..."
	@for patch in $(PATCHDIR)/**/*.patch; do \
		if [ -f "$$patch" ]; then \
			echo "Applying $$patch"; \
			cd $(WORKDIR) && patch -p1 < "$$patch" || true; \
		fi; \
	done
	@echo ""
	@echo "============================================"
	@echo "IMPORTANT: Copy config AFTER all packages!"
	@echo "1. ./scripts/feeds update -a"
	@echo "2. ./scripts/feeds install -a"
	@echo "3. cp -r /tmp/argon /vendor/package/luci-theme-argon"
	@echo "4. cp -r /tmp/amneziawg /vendor/package/amneziawg"
	@echo "5. cp -r /tmp/zapret/docs/compile/openwrt/package/zapret /vendor/package/"
	@echo "6. rsync -av /tmp/files/ /vendor/"
	@echo "7. cp /tmp/device.config /vendor/.config"
	@echo "8. make defconfig"
	@echo "============================================"
	@echo ""
	docker run -it --rm \
		--name $(CONTAINER_NAME) \
		--user $(shell id -u):$(shell id -g) \
		-e FORCE_UNSAFE_CONFIGURE=1 \
		-e REVISION=custom \
		-e SOURCE_DATE_EPOCH=$(NOW) \
		-e VERSION=$(VERSION) \
		-v $(WORKDIR):/vendor \
		-v $(CONFIG_FILE):/tmp/device.config:ro \
		-v $(ARGONDIR):/tmp/argon:ro \
		-v $(AWGDIR):/tmp/amneziawg:ro \
		-v $(ZAPRETDIR):/tmp/zapret:ro \
		-v $(CURDIR)/files:/tmp/files:ro \
		-v $(PATCHDIR)/luci:/tmp/luci-overlay:ro \
		$(IMAGE_NAME)

clean:
	docker rmi $(IMAGE_NAME) || true

clean-submodule:
	@echo "Resetting OpenWRT submodule to clean state..."
	cd $(WORKDIR) && git clean -fdx && git reset --hard HEAD
	@echo "Submodule cleaned!"

clean-full:
	@echo "===> FULL CLEAN: Removing ALL build artifacts from vendor/openwrt..."
	@cd $(WORKDIR) && rm -rf bin build_dir staging_dir tmp dl .config .config.old feeds/*/tmp feeds/*/.packageinfo feeds/*.index feeds/*.targetindex key-build* package/feeds
	@echo "===> Running git clean -fdX (ignored files)..."
	@cd $(WORKDIR) && git clean -fdX
	@echo "===> Running git reset --hard..."
	@cd $(WORKDIR) && git reset --hard HEAD
	@echo ""
	@echo "===> Checking what remains..."
	@cd $(WORKDIR) && git status --short
	@echo ""
	@echo "===> Listing top-level directories..."
	@cd $(WORKDIR) && ls -la | grep "^d"
	@echo ""
	@echo "Full clean complete!"

clean-output:
	@echo "Removing build artifacts from output directory..."
	@if [ -d "$(OUTPUTDIR)" ]; then \
		rm -rf $(OUTPUTDIR)/*; \
		echo "Output directory cleaned!"; \
	else \
		echo "Output directory does not exist."; \
	fi

# Device-specific targets
uboost-1800:
	$(MAKE) compile DEVICE=uboost-1800

uboost-3000:
	$(MAKE) compile DEVICE=uboost-3000
