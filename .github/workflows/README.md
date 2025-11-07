# GitHub Actions CI/CD

Automated build pipeline for OpenWRT custom firmware.

## Workflow Overview

The `build.yml` workflow automatically builds firmware images for all supported devices and publishes them to GitHub Releases.

### Triggers

1. **Tag Push**: Automatically runs when you push a tag starting with `v` (e.g., `v1.0.0`, `v2.1.3`)
2. **Manual Dispatch**: Can be triggered manually from GitHub Actions UI with custom tag name

### Build Matrix

Builds firmware for all supported devices in parallel:
- Uboost 1800
- Uboost 3000 (MT7981B)

## Usage

### Automatic Release (Recommended)

Create and push a git tag:

```bash
# Create a new tag
git tag v1.0.0

# Push the tag to GitHub
git push origin v1.0.0
```

The workflow will automatically:
1. Build Docker image
2. Build firmware for all devices
3. Create a GitHub Release with the tag name
4. Upload all firmware files to the release

### Manual Release

1. Go to **Actions** tab in GitHub repository
2. Select **Build OpenWRT Firmware** workflow
3. Click **Run workflow**
4. Enter release tag name (e.g., `v1.0.1`)
5. Click **Run workflow** button

### Checking Build Status

1. Go to **Actions** tab
2. Click on the running/completed workflow
3. View logs for each device build
4. Download artifacts if needed (available for 30 days)

## Release Artifacts

Each release includes:

### Firmware Images
- `openwrt-mediatek-filogic-uboost-1800-squashfs-factory.bin`
- `openwrt-mediatek-filogic-uboost-1800-squashfs-sysupgrade.bin`
- `openwrt-mediatek-filogic-uboost-3000-squashfs-factory.bin`
- `openwrt-mediatek-filogic-uboost-3000-squashfs-sysupgrade.bin`

### Checksums
- `sha256sums-uboost-1800.txt` - Per-device checksums
- `sha256sums-uboost-3000.txt` - Per-device checksums
- `sha256sums-all.txt` - Combined checksums for all files

### Build Logs
Available as workflow artifacts (not in release):
- `build-uboost-1800.log`
- `build-uboost-3000.log`

## Workflow Details

### Build Steps

1. **Checkout**: Clones repository with submodules
2. **Docker Setup**: Prepares Docker Buildx
3. **Disk Cleanup**: Frees up ~30GB disk space on runner
4. **Docker Build**: Creates `owrt-builder` image
5. **Firmware Build**: Runs `make <device>` with verbose logging
6. **Artifact Upload**: Uploads build results
7. **Release Creation**: Creates GitHub Release with all artifacts

### Resource Management

- **Build Time**: ~1-2 hours per device (parallel builds)
- **Disk Space**: ~50GB required (freed up automatically)
- **Retention**: Workflow artifacts kept for 30 days
- **Releases**: Permanent until manually deleted

### Build Matrix Strategy

Builds run in parallel using GitHub Actions matrix strategy:
```yaml
strategy:
  matrix:
    device: [uboost-1800, uboost-3000]
```

This creates 2 parallel jobs for faster overall build time.

## Troubleshooting

### Build Fails

1. Check workflow logs in Actions tab
2. Look for errors in specific device job
3. Download build log artifact for detailed compilation output
4. Test build locally: `make <device> VERBOSE=1`

### Release Not Created

- Ensure tag starts with `v` (e.g., `v1.0.0`, not `1.0.0`)
- Check if release already exists with same tag
- Verify GITHUB_TOKEN has proper permissions

### Artifacts Missing

- Check if build completed successfully
- Verify `output/mediatek/filogic/` directory contains `.bin` files
- Review "Prepare artifacts" step logs

### Disk Space Issues

If builds fail due to disk space:
1. Check "Free up disk space" step executed successfully
2. May need to reduce parallel builds or add more cleanup

## Best Practices

### Versioning

Use semantic versioning for tags:
- `v1.0.0` - Major release
- `v1.1.0` - Minor update (new features)
- `v1.1.1` - Patch release (bug fixes)
- `v1.2.0-rc1` - Release candidate

### Testing Before Release

```bash
# Test locally before creating release
make clean
make build
make uboost-3000 VERBOSE=1

# If successful, create release
git tag v1.0.0
git push origin v1.0.0
```

### Release Notes

After automatic release creation, consider editing the release to add:
- Changelog
- Known issues
- Upgrade notes
- Configuration changes

## Customization

### Adding New Device

1. Add device to matrix in `build.yml`:
```yaml
strategy:
  matrix:
    device: [uboost-1800, uboost-3000, new-device]
```

2. Ensure device config exists: `configs/config-new-device`

3. Update release body template with new device info

### Changing Triggers

Edit the `on:` section in `build.yml`:

```yaml
on:
  push:
    branches: [master]  # Build on every push to master
    tags: ['v*']        # Build on version tags
  pull_request:         # Build on PRs
  schedule:             # Periodic builds
    - cron: '0 0 * * 0'  # Weekly on Sunday
```

### Build Optimization

To speed up builds:
- Use GitHub-hosted larger runners (paid)
- Enable build caching (add cache steps)
- Reduce verbosity: remove `VERBOSE=1` flag

## Monitoring

### Build Notifications

GitHub automatically sends notifications for:
- Failed workflow runs
- Completed releases

Configure in: **Settings** → **Notifications** → **Actions**

### Status Badges

Add to README.md:
```markdown
![Build Status](https://github.com/YOUR_USERNAME/YOUR_REPO/workflows/Build%20OpenWRT%20Firmware/badge.svg)
```

## Security

### Secrets

No secrets required for basic builds. If adding features that need authentication:

1. Go to **Settings** → **Secrets and variables** → **Actions**
2. Add repository secrets
3. Reference in workflow: `${{ secrets.SECRET_NAME }}`

### Permissions

Workflow uses default `GITHUB_TOKEN` with:
- `contents: write` - For creating releases
- `actions: read` - For downloading artifacts

## Further Reading

- [GitHub Actions Documentation](https://docs.github.com/en/actions)
- [Workflow Syntax](https://docs.github.com/en/actions/reference/workflow-syntax-for-github-actions)
- [OpenWRT Build System](https://openwrt.org/docs/guide-developer/build-system/use-buildsystem)
