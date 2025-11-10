# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Custom OpenWRT build system for creating firmware images with integrated AmneziaWG VPN, Zapret DPI bypass tools, Argon LuCI theme, and customized LuCI web interface. Uses Docker-based builds with patch management and file overlays to avoid modifying the upstream OpenWRT submodule directly.

## Build Commands

### Quick Build
```bash
# Build for specific device (recommended)
make uboost-3000              # Uboost 3000 (MT7981B)
make uboost-1800              # Uboost 1800

# Build with custom device config
make compile DEVICE=<device-name> # Uses configs/config-<device-name>

# Build with default .config
make compile                  # Uses root .config file

# Interactive shell for menuconfig/manual builds
make shell                    # Opens bash in container
make run DEVICE=<device-name> # Prepared shell with config
```

### Available Makefile Targets
```bash
make help               # Show all available targets and configs
make build              # Build Docker image (owrt-builder)
make compile            # Build OpenWRT (non-interactive)
make compile VERBOSE=1  # Build with detailed logging (OpenWRT V=s)
make run                # Prepare env and open interactive shell
make shell              # Bare interactive shell in container
make clean              # Remove Docker image
make clean-submodule    # Reset OpenWRT submodule to clean state
make clean-full         # Full clean (including toolchain and build_dir)
make clean-output       # Remove build artifacts from output directory
make uboost-1800        # Shortcut: make compile DEVICE=uboost-1800
make uboost-3000        # Shortcut: make compile DEVICE=uboost-3000
```

### Build Logging and Debugging

All builds automatically create detailed logs in `logs/` directory with timestamps:
```bash
# Normal build (less verbose output)
make uboost-3000

# Verbose build (OpenWRT V=s mode - shows all compilation details)
make uboost-3000 VERBOSE=1

# View latest build log
tail -f logs/build-*.log

# Search for errors in latest log
grep -i "error\|failed" $(ls -t logs/build-*.log | head -1)
```

**Build Log Contents:**
- Timestamped step-by-step progress (7 steps total for compile, 6 steps for run)
- File operations (rsync, cp) with counts
- Patch application results (success/failure per patch)
- OpenWRT feeds update and installation
- Full compilation output (especially with VERBOSE=1)
- Final artifacts location and sizes

**Log Files:** `logs/build-YYYYMMDD-HHMMSS.log` (git-ignored)

See [logs/README.md](logs/README.md) for more details on log management and troubleshooting.

### Docker Image Management
```bash
make build          # Build Docker image (owrt-builder)
make clean          # Remove Docker image
docker images       # List Docker images
```

### Common Development Workflow
```bash
# 1. Update submodules (first time setup)
git submodule update --init --recursive

# 2. Build Docker image
make build

# 3. Interactive configuration
make shell
cd /vendor
make menuconfig     # Configure OpenWRT options
exit

# 4. Save new config
cp vendor/openwrt/.config configs/config-<device-name>

# 5. Build with new config
make compile DEVICE=<device-name>
```

### Testing Single Components
```bash
# Build specific package inside container
make shell
cd /vendor
make package/zapret/compile V=s
make package/amneziawg/compile V=s
```

## Architecture

### Directory Structure
- `vendor/openwrt/` - OpenWRT v24.10.4 submodule (78b23a2) - NEVER manually edit
- `vendor/amneziawg/` - AmneziaWG kernel module submodule (ea2bf16)
- `vendor/zapret/` - Zapret v71 DPI bypass tools submodule (02badb3)
- `vendor/luci-theme-argon/` - Argon LuCI theme submodule (master)
- `patches/` - Patches, DTS files, and LuCI overlays applied during build
  - `mediatek/dts/` - Device Tree files
  - `mediatek/*.patch` - Patches for OpenWRT sources
  - `luci/` - LuCI web interface customizations (file overlays)
- `configs/` - Device-specific OpenWRT configurations
  - `config-uboost-1800` - Uboost 1800 config
  - `config-uboost-3000` - Uboost 3000 MT7981B config
  - `README.md` - Configuration documentation
- `files/` - Custom files to include in firmware (copied via rsync)
  - `etc/config/network` - Network configuration overlay
  - `package/` - Custom OpenWRT packages (5 packages)
    - `custom-theme` - Custom Argon theme (CSS, logos, fonts, background)
    - `uboost-custom-menu` - Custom LuCI menu entries
    - `uboost-integration` - Integration services for DPI and VPN
    - `uboost-rename` - Device naming customization
    - `uboost-router-api` - Router API and management interface
- `logs/` - Build logs directory (git-ignored)
  - `build-*.log` - Timestamped logs for each build
  - `README.md` - Log management and troubleshooting guide
- `output/` - Build artifacts directory (git-ignored)
  - Firmware images (.bin files)
  - Checksums and manifests

### Build Flow
The build process (triggered by `make compile` or device-specific targets like `make uboost-3000`) follows these steps:

1. **Config Selection**:
   - If `DEVICE` variable set: uses `configs/config-$(DEVICE)`
   - Otherwise: uses root `.config` file
   - Validates config file exists or exits with error

2. **Reset Submodule**:
   - Runs `git reset --hard HEAD` in `vendor/openwrt/`
   - Runs `git clean -fd` to remove untracked files
   - Ensures clean state for reproducible builds

3. **Copy Custom Files**:
   - rsync copies `files/` overlay to `vendor/openwrt/`
   - Preserves directory structure (e.g., `files/etc/config/network`)

4. **Copy Config**:
   - Selected config file copied to `vendor/openwrt/.config`
   - This becomes the build configuration

5. **Integrate Zapret**:
   - Base package: `zapret/docs/compile/openwrt/package/zapret` → `vendor/openwrt/package/zapret/`
   - Components: nfqws, tpws, mdig, ip2net copied into package structure

6. **Integrate Argon Theme**:
   - Entire theme copied: `vendor/luci-theme-argon/` → `vendor/openwrt/package/luci-theme-argon/`

7. **Copy DTS Files**:
   - All `.dts` and `.dtsi` from `patches/` → `vendor/openwrt/target/linux/mediatek/dts/`
   - Makes device tree definitions available to build

8. **Apply Patches**:
   - All `.patch` files from `patches/**/*.patch` applied with `patch -p1`
   - Failures silently ignored (`|| true`) to allow partial patching
   - Patches typically modify `target/linux/mediatek/image/filogic.mk`

9. **Docker Build**:
   - Runs in container as current user (`$(id -u):$(id -g)`)
   - Working directory: `/vendor` (mounted from `vendor/openwrt/`)
   - Volume mounts:
     - AmneziaWG: `/vendor/package/amneziawg`
     - LuCI overlays: `/tmp/luci-overlay` (read-only)
   - Executes:
     - `./scripts/feeds update -a` - Update package feeds
     - `./scripts/feeds install -a` - Install all packages
     - `rsync -av /tmp/luci-overlay/ /vendor/feeds/luci/modules/` - Apply LuCI customizations
     - `make defconfig` - Generate default config from .config
     - `make -j$(nproc)` - Parallel build

10. **Copy Build Artifacts**:
   - Creates `output/` directory if not exists
   - Copies all build artifacts from `vendor/openwrt/bin/targets/` to `output/`
   - Uses `rsync --delete` to ensure clean output directory
   - Lists all built firmware images for verification

11. **Cleanup**:
   - After copying artifacts: `git clean -fd` removes temporary files from submodule
   - Submodule remains in clean state without build artifacts

### Key Design Principles
- **Submodule Immutability**: The `vendor/openwrt/` submodule is reset to clean state on every build
- **Patch-Based Customization**: All device-specific changes done via patches in `patches/` directory
- **Config Separation**: Device configs stored separately in `configs/` directory
- **Docker Isolation**: All builds run in containerized environment for reproducibility
- **Clean Repository**: Build artifacts automatically moved to `output/` directory to prevent repository pollution

## Adding New Device Support

### Required Files
1. **DTS File**: `patches/mediatek/dts/mt7981b-<device>.dts`
2. **Patch File**: `patches/mediatek/00X-add-<device>.patch` (adds device to `filogic.mk`)
3. **Config File**: `configs/config-<device>`

### Patch Creation Workflow
```bash
# 1. Make changes in OpenWRT submodule
cd vendor/openwrt
# Edit target/linux/mediatek/image/filogic.mk

# 2. Create patch
git diff > ../../patches/mediatek/00X-add-<device>.patch

# 3. Reset submodule
git reset --hard HEAD

# 4. Test patch application
patch -p1 --dry-run < ../../patches/mediatek/00X-add-<device>.patch
```

### Example Patch Structure
```diff
--- a/target/linux/mediatek/image/filogic.mk
+++ b/target/linux/mediatek/image/filogic.mk
@@ -XXX,X +XXX,XX @@
+define Device/<device-name>
+  DEVICE_VENDOR := Vendor
+  DEVICE_MODEL := Model
+  DEVICE_DTS := mt7981b-<device-name>
+  DEVICE_DTS_DIR := ../dts
+  ...
+endef
+TARGET_DEVICES += <device-name>
```

## Configuration Management

### Device Configurations
- `config-uboost-1800`: Uboost 1800 device
- `config-uboost-3000`: Uboost 3000 (MT7981B, MediaTek Filogic target)

### Key Config Options for MT7981B
```
CONFIG_TARGET_mediatek=y
CONFIG_TARGET_mediatek_filogic=y
CONFIG_TARGET_mediatek_filogic_DEVICE_<device>=y
CONFIG_PACKAGE_kmod-mt7915e=y          # WiFi driver
CONFIG_PACKAGE_kmod-mt7981-firmware=y  # MT7981 firmware
CONFIG_PACKAGE_kmod-amneziawg=y        # VPN module
CONFIG_PACKAGE_zapret=y                # DPI bypass
```

### Creating New Config
```bash
make shell
cd /vendor
make menuconfig
# Configure as needed, then exit
cp .config /configs/config-<device-name>  # Note: path is relative to container
```

## Component Integration

### AmneziaWG
- Mounted as Docker volume: `-v $(AWGDIR):/vendor/package/amneziawg`
- Packages: `kmod-amneziawg`, `amneziawg-tools`
- No explicit copy step needed (volume mount handles it)

### Zapret
- Copied explicitly during build (`make compile`):
  - Base package from `zapret/docs/compile/openwrt/package/zapret`
  - nfqws from `zapret/nfq/*`
  - tpws, mdig, ip2net directories
- Components: nfqws, tpws, mdig, ip2net

### Argon Theme
- Copied explicitly during build (`make compile`):
  - Entire theme directory from `vendor/luci-theme-argon/` → `vendor/openwrt/package/luci-theme-argon/`
- Modern, responsive LuCI theme with dark mode support
- Configured in device configs with `CONFIG_PACKAGE_luci-theme-argon=y`

### LuCI Customizations
- Located in `patches/luci/` directory
- File overlay approach (not patches) to customize LuCI web interface
- **Minimal customizations**: Only menu structure and ACL files (7 files total)
- Modules customized:
  - `luci-mod-status` - Hidden menu items: Firewall, Logs, Processes (3 files: menu.json, acl.json, index.ut)
  - `luci-mod-system` - Hidden menu items: System settings, SSH, Startup, etc. (2 files: menu.json, acl.json)
  - `luci-mod-network` - Hidden menu items: Switch, Routes, Firewall (2 files: menu.json, acl.json)
- Applied during Docker build after feeds installation
- Mounted read-only to `/tmp/luci-overlay` and synced to `/vendor/feeds/luci/modules/`
- **No JavaScript changes** - all page implementations remain standard OpenWRT
- See [patches/luci/README.md](patches/luci/README.md) for details

### Custom Files
- Place in `files/` directory (e.g., `files/etc/config/network`)
- Automatically copied via rsync during build
- Follows OpenWRT file overlay structure

## Build Output

### Output Location
Build artifacts are automatically copied to: `output/`

After build, firmware images and all build artifacts are copied from the OpenWRT submodule (`vendor/openwrt/bin/targets/`) to the `output/` directory in the project root. The submodule's build directory is then cleaned to prevent repository pollution.

### Firmware Files
For Uboost 3000 (MT7981B), after build you'll find:
```
output/mediatek/filogic/
├── openwrt-mediatek-filogic-uboost-3000-squashfs-sysupgrade.bin  # For OTA updates
├── openwrt-mediatek-filogic-uboost-3000-squashfs-factory.bin     # For initial flash
├── sha256sums                                                     # Checksums
├── openwrt-mediatek-filogic-uboost-3000.manifest                 # Package list
└── packages/                                                      # Built .ipk packages
```

### Build Artifacts Structure
```
output/
└── mediatek/filogic/          # Target architecture directory
    ├── *.bin                  # Firmware images
    ├── sha256sums             # Checksums
    ├── *.manifest             # Package lists
    └── packages/              # Built .ipk packages for this target
```

### Image Types
- **factory.bin**: Full image for initial installation via bootloader/recovery
- **sysupgrade.bin**: OTA upgrade image for existing OpenWRT installations
- Size limit: 49152k (configured in config file)

### Verifying Build
```bash
# Check firmware file size
ls -lh output/mediatek/filogic/*.bin

# Verify checksums
cd output/mediatek/filogic/
sha256sum -c sha256sums

# List included packages
cat output/mediatek/filogic/openwrt-mediatek-filogic-uboost-3000.manifest
```

### Cleaning Build Artifacts
```bash
# Remove all build artifacts from output directory
make clean-output
```

## Environment Variables

Set during Docker build:
- `SOURCE_DATE_EPOCH`: Timestamp for reproducible builds (set from `NOW` variable)
- `REVISION`: Set to "custom"
- `VERSION`: Build version (from `VERSION_DATE` and `VERSION_BUILD`)
- `FORCE_UNSAFE_CONFIGURE`: Required for building as non-root

## Important Notes

### Submodule Management
- NEVER commit changes inside `vendor/openwrt/` submodule
- All customizations must be patches or config files
- `make run` and `make shell` both reset the submodule automatically
- Use `make clean-submodule` to manually reset if needed

### Patch Application
- Patches applied with `|| true` - failures are silently ignored
- Test patches with `patch -p1 --dry-run < patch-file` before committing
- When updating OpenWRT submodule version, patches may need regeneration

### Docker Build Context
- Build runs as `$(id -u):$(id -g)` to preserve file ownership
- Working directory inside container: `/vendor`
- AmneziaWG package mounted (not copied)
- Feeds updated/installed on every build

### Common Issues
- **"Config file not found"**: Check path in `configs/config-<device>`
- **Patch fails**: May need updating after OpenWRT submodule update
- **Device not in menuconfig**: Ensure DTS copied and patch applied before running menuconfig
- **Submodule dirty**: Run `make clean-submodule` to reset

## Git Workflow Notes
- This is a monorepo with git submodules
- Submodules tracked:
  - `vendor/openwrt` - OpenWRT v24.10.4 (commit: 78b23a2)
  - `vendor/amneziawg` - AmneziaWG master (commit: ea2bf16)
  - `vendor/zapret` - Zapret v71 (commit: 02badb3)
- Initializing submodules: `git submodule update --init --recursive`
- Updating submodules: `git submodule update --remote --merge`
- Checking submodule status: `git submodule status`
- **IMPORTANT**: NEVER commit changes to submodule content
- Always commit config file changes separately from patch changes for clarity
- Commit structure recommendations:
  - Configs: "Update config-<device>: description"
  - Patches: "Add/Update patch for <device>: description"
  - DTS: "Add/Update DTS for <device>: description"

## Maintenance

### Updating OpenWRT Version
When updating OpenWRT submodule to a new version:
1. Update submodule: `cd vendor/openwrt && git checkout <new-tag>`
2. Test all patches: patches may need regeneration
3. Update CLAUDE.md and README.md with new version
4. Rebuild configs if needed: `make shell && make menuconfig`

### Patch Maintenance
After OpenWRT updates, patches may fail to apply:
1. Apply patch manually to identify conflicts
2. Resolve conflicts in submodule
3. Regenerate patch: `git diff > ../../patches/mediatek/XXX.patch`
4. Reset submodule: `git reset --hard HEAD`
5. Test build with new patch

## Common Workflows

### Building Firmware for Production
```bash
# 1. Ensure submodules are up to date
git submodule update --init --recursive

# 2. Build Docker image (first time or after Dockerfile changes)
make build

# 3. Build firmware for specific device
make uboost-3000

# 4. Verify output
ls -lh output/mediatek/filogic/*.bin

# 5. (Optional) Clean old build artifacts
make clean-output
```

### Testing Configuration Changes
```bash
# 1. Open interactive shell
make shell

# 2. Inside container: configure
cd /vendor
make menuconfig

# 3. Save configuration
cp .config /configs/config-test

# 4. Exit and build with new config
exit
make run DEVICE=test
```

### Debugging Build Failures
```bash
# 1. Check the latest build log
less $(ls -t logs/build-*.log | head -1)

# 2. Search for errors in the log
grep -A10 -B10 "Error\|FAILED\|fatal" $(ls -t logs/build-*.log | head -1)

# 3. Clean rebuild with verbose mode
make clean-submodule
make clean
make build
make compile VERBOSE=1  # or make uboost-3000 VERBOSE=1

# 4. Interactive debugging (for advanced troubleshooting)
make shell
cd /vendor
make V=s 2>&1 | tee manual-build.log

# 5. Check specific package compilation
make package/zapret/compile V=s
make package/amneziawg/compile V=s
```

**Build Log Analysis:**
- All builds automatically log to `logs/build-YYYYMMDD-HHMMSS.log`
- Use `VERBOSE=1` for detailed OpenWRT compilation output (V=s mode)
- Each log shows 10 numbered steps with timestamps
- Failed patches and package errors are clearly marked
- See [logs/README.md](logs/README.md) for log management tips

### Adding Custom Package
```bash
# 1. Add package to files/ or copy to vendor/openwrt/package/
# 2. Update config to include package
make shell
cd /vendor
make menuconfig  # Select your package
cp .config /configs/config-<device>

# 3. Test build
exit
make compile DEVICE=<device>
```

## FAQ

**Q: Why does the build reset the submodule every time?**
A: This ensures reproducible builds. All customizations are applied via patches, configs, and file overlays, keeping the submodule clean.

**Q: Can I modify files in vendor/openwrt/ directly?**
A: No. All changes will be lost on next build. Use patches for source code changes, configs for build settings, and files/ for overlay files.

**Q: How do I update to a newer OpenWRT version?**
A: Update the submodule (`cd vendor/openwrt && git checkout v24.10.5`), test that patches still apply, regenerate if needed, and update documentation.

**Q: Why use Docker for builds?**
A: Docker provides consistent build environment, isolates dependencies, and allows reproducible builds across different host systems.

**Q: How do I add support for a new device?**
A: Create a DTS file in `patches/mediatek/dts/`, create a patch for `filogic.mk`, create a config file, and build with `make compile DEVICE=<device>`.

**Q: What if a patch fails to apply?**
A: Patches are applied with `|| true` so builds continue. Check if device is properly added to menuconfig. For critical patches, manually apply and regenerate.

**Q: Can I build without Docker?**
A: Not recommended. The Makefile is designed for Docker builds. Manual builds require setting up OpenWRT build dependencies on host system.

**Q: How do I include custom kernel modules?**
A: Add kernel config options in device config file, or create a package in `files/` directory following OpenWRT package structure.
