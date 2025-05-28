#!/usr/bin/env bash

./scripts/feeds update -a
./scripts/feeds install -a
make menuconfig
make defconfig
make -j$(nproc)
