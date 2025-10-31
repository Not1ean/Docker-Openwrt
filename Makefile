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

.PHONY: build run shell clean clean-submodule clean-output uboost-1800 uboost-3000 help

help:
	@echo "OpenWRT Build System"
	@echo ""
	@echo "Available targets:"
	@echo "  make build            - Build Docker image"
	@echo "  make run              - Build OpenWRT with default config (.config)"
	@echo "  make shell            - Start interactive shell in container"
	@echo "  make clean            - Remove Docker image"
	@echo "  make clean-submodule  - Reset OpenWRT submodule to clean state"
	@echo "  make clean-output     - Remove build artifacts from output directory"
	@echo ""
	@echo "Device-specific builds:"
	@echo "  make uboost-1800      - Build for Uboost 1800"
	@echo "  make uboost-3000      - Build for Uboost 3000"
	@echo ""
	@echo "Custom device:"
	@echo "  make run DEVICE=<name>  - Build with configs/config-<name>"
	@echo ""
	@echo "Verbose mode:"
	@echo "  make run VERBOSE=1    - Build with detailed logging (OpenWRT V=s mode)"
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
	$(call log_step,Starting OpenWRT build)
	$(call log_info,Config file: $(CONFIG_FILE))
	$(call log_info,Device: $(if $(DEVICE),$(DEVICE),default))
	$(call log_info,Verbose mode: $(if $(filter 1,$(VERBOSE)),ENABLED (V=s),DISABLED))
	$(call log_info,Build log: $(BUILD_LOG))
	@if [ ! -f "$(CONFIG_FILE)" ]; then \
		echo "Error: Config file $(CONFIG_FILE) not found!" | tee -a $(BUILD_LOG); \
		exit 1; \
	fi
	$(call log_step,Step 1/10: Validating configuration)
	$(call log_done,Config file exists and is readable)
	$(call log_step,Step 2/10: Resetting OpenWRT submodule to clean state)
	@cd $(WORKDIR) && git clean -fdx 2>&1 | tee -a $(BUILD_LOG) && git reset --hard HEAD 2>&1 | tee -a $(BUILD_LOG)
	$(call log_done,Submodule reset complete)
	$(call log_step,Step 3/10: Copying custom files overlay)
	@rsync -avh files $(WORKDIR)/ 2>&1 | tee -a $(BUILD_LOG) | tail -3
	$(call log_done,Custom files copied: $$(find files -type f | wc -l) files)
	$(call log_step,Step 4/10: Copying device configuration)
	@cp -v $(CONFIG_FILE) $(WORKDIR)/.config 2>&1 | tee -a $(BUILD_LOG)
	$(call log_done,Configuration copied successfully)
	$(call log_step,Step 5/10: Integrating Zapret package)
	@cp -r $(ZAPRETDIR)/docs/compile/openwrt/package/zapret $(WORKDIR)/package/ 2>&1 | tee -a $(BUILD_LOG)
	@cp -r $(ZAPRETDIR)/nfq/* $(WORKDIR)/package/zapret/nfqws/ 2>&1 | tee -a $(BUILD_LOG)
	@cp -r $(ZAPRETDIR)/tpws $(WORKDIR)/package/zapret/tpws/ 2>&1 | tee -a $(BUILD_LOG)
	@cp -r $(ZAPRETDIR)/mdig $(WORKDIR)/package/zapret/mdig/ 2>&1 | tee -a $(BUILD_LOG)
	@cp -r $(ZAPRETDIR)/ip2net $(WORKDIR)/package/zapret/ip2net/ 2>&1 | tee -a $(BUILD_LOG)
	$(call log_done,Zapret components integrated)
	$(call log_step,Step 6/10: Integrating Argon theme)
	@cp -r $(ARGONDIR) $(WORKDIR)/package/luci-theme-argon 2>&1 | tee -a $(BUILD_LOG)
	$(call log_done,Argon theme copied)
	$(call log_step,Step 7/10: Copying device tree files)
	@find $(PATCHDIR) -name "*.dts" -o -name "*.dtsi" | while read dts; do \
		cp -v "$$dts" $(WORKDIR)/target/linux/mediatek/dts/ 2>&1 | tee -a $(BUILD_LOG); \
	done
	$(call log_done,Copied $$(find $(PATCHDIR) -name '*.dts' -o -name '*.dtsi' | wc -l) DTS files)
	$(call log_step,Step 8/10: Applying patches)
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
	$(call log_step,Step 9/10: Running Docker build)
	$(call log_info,Starting containerized OpenWRT build (this may take a while)...)
	@docker run --rm \
		--name $(CONTAINER_NAME) \
		--user $(shell id -u):$(shell id -g) \
		-e FORCE_UNSAFE_CONFIGURE=1 \
		-e REVISION=custom \
		-e SOURCE_DATE_EPOCH=$(NOW) \
		-e VERSION=$(VERSION) \
		-v $(WORKDIR):/vendor \
		-v $(AWGDIR):/vendor/package/amneziawg \
		-v $(PATCHDIR)/luci:/tmp/luci-overlay:ro \
		$(IMAGE_NAME) \
		bash -c "set -e; \
			echo '[Build] Updating package feeds...' && \
			cd /vendor && ./scripts/feeds update -a && \
			echo '[Build] Installing package feeds...' && \
			./scripts/feeds install -a && \
			if [ -d /tmp/luci-overlay ]; then \
				echo '[Build] Applying LuCI customizations...' && \
				rsync -av /tmp/luci-overlay/ /vendor/feeds/luci/modules/; \
			fi && \
			echo '[Build] Generating default config...' && \
			make defconfig && \
			echo '[Build] Starting compilation (parallel jobs: $$(nproc), verbose: $(VERBOSE))...' && \
			env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL make $(MAKE_VERBOSE) -j$$(nproc)" \
		2>&1 | tee -a $(BUILD_LOG) || (echo "[$(shell date '+%Y-%m-%d %H:%M:%S')] ===> Docker build FAILED - check $(BUILD_LOG) for details" | tee -a $(BUILD_LOG); exit 1)
	$(call log_done,Docker build completed successfully)
	$(call log_step,Step 10/10: Copying build artifacts)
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
	cd $(WORKDIR) && git clean -fdx && git reset --hard HEAD
	cp -r $(ZAPRETDIR)/docs/compile/openwrt/package/zapret $(WORKDIR)/package/;
	cp -r $(ZAPRETDIR)/nfq $(WORKDIR)/package/zapret/nfqws/;
	cp -r $(ZAPRETDIR)/tpws $(WORKDIR)/package/zapret/tpws/;
	cp -r $(ZAPRETDIR)/mdig $(WORKDIR)/package/zapret/mdig/;
	cp -r $(ZAPRETDIR)/ip2net $(WORKDIR)/package/zapret/ip2net/;
	@echo "Copying Argon theme..."
	cp -r $(ARGONDIR) $(WORKDIR)/package/luci-theme-argon;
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
	docker run -it --rm \
		--name $(CONTAINER_NAME) \
		--user $(shell id -u):$(shell id -g) \
		-e FORCE_UNSAFE_CONFIGURE=1 \
		-e REVISION=custom \
		-e SOURCE_DATE_EPOCH=$(NOW) \
		-e VERSION=$(VERSION) \
		-v $(WORKDIR):/vendor \
		-v $(AWGDIR):/vendor/package/amneziawg \
		-v $(PATCHDIR)/luci:/tmp/luci-overlay:ro \
		$(IMAGE_NAME)

clean:
	docker rmi $(IMAGE_NAME) || true

clean-submodule:
	@echo "Resetting OpenWRT submodule to clean state..."
	cd $(WORKDIR) && git clean -fdx && git reset --hard HEAD
	@echo "Submodule cleaned!"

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
	$(MAKE) run DEVICE=uboost-1800

uboost-3000:
	$(MAKE) run DEVICE=uboost-3000
