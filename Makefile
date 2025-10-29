IMAGE_NAME = owrt-builder
CONTAINER_NAME = owrt-builder
WORKDIR = $(CURDIR)/vendor/openwrt
AWGDIR = $(CURDIR)/vendor/amneziawg
ZAPRETDIR = $(CURDIR)/vendor/zapret
PATCHDIR = $(CURDIR)/patches
CONFIGDIR = $(CURDIR)/configs
NOW := $(shell date +%s)
VERSION_DATE="250511"
VERSION_BUILD="r$(echo 71874 | cut -c1-2)"
VERSION="${VERSION_DATE}-${VERSION_BUILD}"

# Device configuration (can be overridden: make run DEVICE=uboost-3000)
DEVICE ?=
ifneq ($(DEVICE),)
  CONFIG_FILE = $(CONFIGDIR)/config-$(DEVICE)
else
  CONFIG_FILE = .config
endif

.PHONY: build run shell clean clean-submodule uboost-1800 uboost-3000 help

help:
	@echo "OpenWRT Build System"
	@echo ""
	@echo "Available targets:"
	@echo "  make build            - Build Docker image"
	@echo "  make run              - Build OpenWRT with default config (.config)"
	@echo "  make shell            - Start interactive shell in container"
	@echo "  make clean            - Remove Docker image"
	@echo "  make clean-submodule  - Reset OpenWRT submodule to clean state"
	@echo ""
	@echo "Device-specific builds:"
	@echo "  make uboost-1800      - Build for Uboost 1800"
	@echo "  make uboost-3000      - Build for Uboost 3000"
	@echo ""
	@echo "Custom device:"
	@echo "  make run DEVICE=<name>  - Build with configs/config-<name>"
	@echo ""
	@echo "Available configs:"
	@ls -1 $(CONFIGDIR)/config-* 2>/dev/null | sed 's|$(CONFIGDIR)/config-|  - |' || echo "  No configs found"

build:
	docker build -t $(IMAGE_NAME) .

run:
	@echo "Building with config: $(CONFIG_FILE)"
	@if [ ! -f "$(CONFIG_FILE)" ]; then \
		echo "Error: Config file $(CONFIG_FILE) not found!"; \
		exit 1; \
	fi
	@echo "Resetting OpenWRT submodule to clean state..."
	cd $(WORKDIR) && git reset --hard HEAD && git clean -fd
	rsync -avPrh files $(WORKDIR)/;
	cp -v $(CONFIG_FILE) $(WORKDIR)/.config;
	cp -r $(ZAPRETDIR)/docs/compile/openwrt/package/zapret $(WORKDIR)/package/;
	cp -r $(ZAPRETDIR)/nfq/* $(WORKDIR)/package/zapret/nfqws/;
	cp -r $(ZAPRETDIR)/tpws $(WORKDIR)/package/zapret/tpws/;
	cp -r $(ZAPRETDIR)/mdig $(WORKDIR)/package/zapret/mdig/;
	cp -r $(ZAPRETDIR)/ip2net $(WORKDIR)/package/zapret/ip2net/;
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
		-e FORCE_UNSAFE_CONFIGURE=1 \
		-e REVISION=custom \
		-e SOURCE_DATE_EPOCH=$(NOW) \
		-e VERSION=$(VERSION) \
		-v $(WORKDIR):/vendor \
		-v $(AWGDIR):/vendor/package/amneziawg \
		$(IMAGE_NAME) \
		bash -c "cd /vendor && ./scripts/feeds update -a && ./scripts/feeds install -a && make defconfig && make -j$$(nproc)";
	rm -rf vendor/files

shell:
	@echo "Resetting OpenWRT submodule to clean state..."
	cd $(WORKDIR) && git reset --hard HEAD && git clean -fd
	cp -r $(ZAPRETDIR)/docs/compile/openwrt/package/zapret $(WORKDIR)/package/;
	cp -r $(ZAPRETDIR)/nfq $(WORKDIR)/package/zapret/nfqws/;
	cp -r $(ZAPRETDIR)/tpws $(WORKDIR)/package/zapret/tpws/;
	cp -r $(ZAPRETDIR)/mdig $(WORKDIR)/package/zapret/mdig/;
	cp -r $(ZAPRETDIR)/ip2net $(WORKDIR)/package/zapret/ip2net/;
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
		-e FORCE_UNSAFE_CONFIGURE=1 \
		-e REVISION=custom \
		-e SOURCE_DATE_EPOCH=$(NOW) \
		-e VERSION=$(VERSION) \
		-v $(WORKDIR):/vendor \
		-v $(AWGDIR):/vendor/package/amneziawg \
		$(IMAGE_NAME)

clean:
	docker rmi $(IMAGE_NAME) || true

clean-submodule:
	@echo "Resetting OpenWRT submodule to clean state..."
	cd $(WORKDIR) && git reset --hard HEAD && git clean -fd
	@echo "Submodule cleaned!"

# Device-specific targets
uboost-1800:
	$(MAKE) run DEVICE=uboost-1800

uboost-3000:
	$(MAKE) run DEVICE=uboost-3000
