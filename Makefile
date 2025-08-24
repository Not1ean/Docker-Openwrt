IMAGE_NAME = owrt-builder
CONTAINER_NAME = owrt-builder
WORKDIR = $(CURDIR)/openwrt
AWGDIR = $(CURDIR)/amneziawg-openwrt
ZAPRETDIR = $(CURDIR)/zapret
NOW := $(shell date +%s)
VERSION_DATE="250511"
VERSION_BUILD="r$(echo 71874 | cut -c1-2)"
VERSION="${VERSION_DATE}-${VERSION_BUILD}"

.PHONY: build run shell clean

build:
	docker build -t $(IMAGE_NAME) .

run:
	rsync -avPrh files $(WORKDIR)/;
	sudo cp -v .config $(WORKDIR)/;
	sudo cp -r $(ZAPRETDIR)/docs/compile/openwrt/package/zapret $(WORKDIR)/package/;
	sudo cp -r $(ZAPRETDIR)/nfq/* $(WORKDIR)/package/zapret/nfqws/;
	sudo cp -r $(ZAPRETDIR)/tpws $(WORKDIR)/package/zapret/tpws/;
	sudo cp -r $(ZAPRETDIR)/mdig $(WORKDIR)/package/zapret/mdig/;
	sudo cp -r $(ZAPRETDIR)/ip2net $(WORKDIR)/package/zapret/ip2net/;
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
	sudo cp -r $(ZAPRETDIR)/docs/compile/openwrt/package/zapret $(WORKDIR)/package/;
	sudo cp -r $(ZAPRETDIR)/nfq $(WORKDIR)/package/zapret/nfqws/;
	sudo cp -r $(ZAPRETDIR)/tpws $(WORKDIR)/package/zapret/tpws/;
	sudo cp -r $(ZAPRETDIR)/mdig $(WORKDIR)/package/zapret/mdig/;
	sudo cp -r $(ZAPRETDIR)/ip2net $(WORKDIR)/package/zapret/ip2net/;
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
