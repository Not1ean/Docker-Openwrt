# LuCI Customizations

This directory contains minimal LuCI web interface customizations applied during the build process.

## Overview

The LuCI interface is loaded from external feeds (`https://git.openwrt.org/project/luci.git`). We use a **file overlay** approach: customized files are copied on top of the standard LuCI modules after feeds are installed, but **before** compilation.

## Philosophy

**Minimalist approach**: We only customize menu structure and access control, not the actual page implementations. This keeps maintenance simple and ensures compatibility with OpenWRT updates.

## Structure

```
patches/luci/
├── luci-mod-status/
│   ├── root/usr/share/luci/menu.d/luci-mod-status.json      # Menu structure
│   ├── root/usr/share/rpcd/acl.d/luci-mod-status.json       # Access control
│   └── ucode/template/admin_status/index.ut                  # Status page template
├── luci-mod-system/
│   ├── root/usr/share/luci/menu.d/luci-mod-system.json      # Menu structure
│   └── root/usr/share/rpcd/acl.d/luci-mod-system.json       # Access control
├── luci-mod-network/
│   ├── root/usr/share/luci/menu.d/luci-mod-network.json     # Menu structure
│   └── root/usr/share/rpcd/acl.d/luci-mod-network.json      # Access control
└── README.md
```

**Total: 7 customization files + 1 README**

## What Gets Customized

### luci-mod-status
**Files**: 3 (menu.json, acl.json, index.ut)

**Menu changes** (`menu.d/luci-mod-status.json`):
- ❌ Removed: Firewall status page
- ❌ Removed: System Log viewer
- ❌ Removed: Kernel Log (dmesg)
- ❌ Removed: Processes monitor
- ❌ Removed: Realtime graphs
- ✅ Kept: Overview, Routes

**ACL changes** (`acl.d/luci-mod-status.json`):
- Simplified permissions for read-only status monitoring

**Template changes** (`ucode/template/admin_status/index.ut`):
- Minor: Added CDATA tags and type attributes to script tags

### luci-mod-system
**Files**: 2 (menu.json, acl.json)

**Menu changes** (`menu.d/luci-mod-system.json`):
- ❌ Removed: System settings page
- ❌ Removed: Router Password change
- ❌ Removed: SSH Access configuration
- ❌ Removed: SSH Keys management
- ❌ Removed: Startup scripts editor
- ❌ Removed: Scheduled Tasks (cron)
- ❌ Removed: Mount Points
- ❌ Removed: LED Configuration
- ❌ Removed: Flash Operations
- ✅ Kept: Administration section (minimal)

**ACL changes** (`acl.d/luci-mod-system.json`):
- Simplified system administration permissions

### luci-mod-network
**Files**: 2 (menu.json, acl.json)

**Menu changes** (`menu.d/luci-mod-network.json`):
- ❌ Removed: Switch configuration
- ❌ Removed: Static Routes
- ❌ Removed: Firewall rules
- ❌ Removed: Remote address utilities
- ✅ Kept: Wireless, Interfaces

**ACL changes** (`acl.d/luci-mod-network.json`):
- Simplified network configuration permissions

## How It Works

During the build process (`make run`):

1. **Feeds Update**: `./scripts/feeds update -a` downloads standard LuCI
2. **Feeds Install**: `./scripts/feeds install -a` installs packages
3. **Apply Customizations**: `rsync -av patches/luci/ vendor/openwrt/feeds/luci/modules/`
   - Overwrites menu JSON files
   - Overwrites ACL JSON files
   - Overwrites status template
4. **Build**: `make defconfig && make` compiles with customized menus

The customizations are mounted read-only into the Docker container at `/tmp/luci-overlay` and applied inside the container after feeds installation.

## Effect

**What users will see:**
- Simplified LuCI menu with fewer options
- Hidden advanced features (SSH, system settings, logs, etc.)
- Cleaner, less cluttered interface

**What stays unchanged:**
- All page implementations remain standard OpenWRT
- No custom JavaScript or modifications to page logic
- Easy to update when OpenWRT releases new versions

## Updating Customizations

### Modifying Menu Structure

1. Edit JSON files in `patches/luci/luci-mod-<name>/root/usr/share/luci/menu.d/`
2. Refer to [LuCI Menu Documentation](https://openwrt.org/docs/guide-developer/luci#menu_structure)
3. Run `make run DEVICE=<device>` to rebuild

Example - Hide a menu item:
```json
// Remove this entire block from menu JSON:
{
  "admin/status/logs": {
    "title": "System Log",
    ...
  }
}
```

### Modifying Access Control

1. Edit JSON files in `patches/luci/luci-mod-<name>/root/usr/share/rpcd/acl.d/`
2. Refer to [RPCD ACL Documentation](https://openwrt.org/docs/techref/rpcd)
3. Rebuild to test

### Reverting to Standard LuCI

To remove all customizations temporarily:
```bash
# Rename the overlay directory
mv patches/luci patches/luci.backup
# Rebuild
make run DEVICE=<device>
# Restore
mv patches/luci.backup patches/luci
```

## Design Decisions

**Why only JSON files (not JavaScript)?**
- **Simpler**: Menu structure is declarative, easy to understand
- **Maintainable**: No risk of breaking page logic
- **Updateable**: OpenWRT updates won't conflict with menu-only changes
- **Sufficient**: Hiding menu items achieves the goal of simplification

**Why not fork LuCI?**
- Requires separate repository
- Makes upstream updates very complex
- File overlay keeps everything in one repository

**Why not use patch files?**
- LuCI feeds are external git repositories
- Patches would conflict with upstream changes
- File overlay is cleaner for JSON configuration files

## Testing

After modifying menu files:

1. Build firmware: `make run DEVICE=uboost-3000`
2. Flash to device or test in VM
3. Verify menu structure at `http://192.168.1.1`
4. Ensure hidden pages return 404 or redirect

## Troubleshooting

**Menu items not hidden:**
- Clear browser cache (Ctrl+F5)
- Check Docker build log for "Applying LuCI customizations..."
- Verify JSON syntax: `cat file.json | jq .`

**Build fails after changing menu:**
- Validate JSON: `jq . < patches/luci/.../menu.json`
- Check for syntax errors (missing commas, brackets)
- Compare with original: `diff patches/luci/.../menu.json vendor/openwrt/feeds/luci/modules/.../menu.json`

**Access denied errors:**
- Review ACL changes in `acl.d/*.json`
- May need to restore some permissions
- Check browser console for 403 errors

## References

- [LuCI Development Guide](https://openwrt.org/docs/guide-developer/luci)
- [LuCI Menu System](https://openwrt.org/docs/guide-developer/luci#menu_structure)
- [RPCD ACL System](https://openwrt.org/docs/techref/rpcd)
- [OpenWRT Feeds](https://openwrt.org/docs/guide-developer/feeds)
