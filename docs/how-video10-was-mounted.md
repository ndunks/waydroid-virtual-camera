# How `/dev/video10` Was Mounted Inside the Waydroid Container

## Root Cause of the Missing Device

1. Waydroid's LXC config generator (`/usr/lib/waydroid/tools/helpers/lxc.py`, function `generate_nodes_lxc_config()`) already scans `/dev/video*`:
   ```python
   for n in glob.glob("/dev/video*"):
       make_entry(n)
   ```
   For each match, `make_entry()` generates a mount-only, optional bind-mount rule:
   ```text
   lxc.mount.entry = /dev/video10 dev/video10 none bind,create=file,optional 0 0
   ```
2. However, `set_lxc_config()` (which writes `/var/lib/waydroid/lxc/waydroid/config_nodes`) is only executed during `waydroid init` (`/usr/lib/waydroid/tools/actions/initializer.py`) and `waydroid upgrade` (`/usr/lib/waydroid/tools/actions/upgrader.py`). It is **not** re-run during normal `waydroid session start` or container startup (`do_start()` in `/usr/lib/waydroid/tools/actions/container_manager.py`).
3. Because `/dev/video10` (`v4l2loopback`, major/minor `81, 0`) did not exist when `config_nodes` was previously generated, the entry was missing from `/var/lib/waydroid/lxc/waydroid/config_nodes`.
4. Note that `container_manager.py` (`set_permissions()`) already runs `chmod 777 -R /dev/video10` on every container start, and the default LXC cgroup configuration already permits access without needing `lxc.cgroup2.devices.allow`.

## Steps Performed

1. **Verified host device and baseline LXC files**
   - Confirmed `/dev/video10` existed on the host (`crwxrwxrwx+ 1 root video 81, 0`) with an active GStreamer `v4l2sink` stream.
   - Confirmed `/usr/lib/waydroid/tools/helpers/lxc.py` matched its clean backup and `/var/lib/waydroid/lxc/waydroid/config_nodes` had no `video10` entry.

2. **Backed up `config_nodes` and regenerated LXC configuration**
   ```bash
   sudo cp -a /var/lib/waydroid/lxc/waydroid/config_nodes /var/lib/waydroid/lxc/waydroid/config_nodes.backup-$(date +%Y%m%d-%H%M%S)
   sudo waydroid upgrade --offline
   ```
   Running `waydroid upgrade --offline` invoked `helpers.lxc.set_lxc_config(args)` through the supported Waydroid lifecycle while preserving user data and existing images, and added:
   ```text
   lxc.mount.entry = /dev/video10 dev/video10 none bind,create=file,optional 0 0
   ```
   to `/var/lib/waydroid/lxc/waydroid/config_nodes`. No `lxc.cgroup2.devices.allow` rules or source edits were added.

3. **Started the Waydroid session**
   ```bash
   waydroid session start
   ```

## Verification

- **Container & LXC config:**
  - `waydroid status` reported `Session: RUNNING` and `Container: RUNNING`.
  - `sudo lxc-info -P /var/lib/waydroid/lxc -n waydroid -sH` reported `RUNNING`.
  - `sudo lxc-info -P /var/lib/waydroid/lxc -n waydroid -c lxc.mount.entry | grep video10` showed:
    `/dev/video10 dev/video10 none bind,create=file,optional 0 0`
- **Device visibility & access inside Android:**
  - `sudo waydroid shell -- ls -l /dev/video10` and `lxc-attach` showed:
    `crwxrwxrwx 1 root 44 81, 0 2026-12-05 23:06 /dev/video10`
  - Opening `/dev/video10` inside the container for both read (`exec 3</dev/video10`) and read-write (`exec 3<>/dev/video10`) succeeded.
- **Camera HAL access check:**
  - Restarting `android.hardware.camera.provider@2.7-external-service` confirmed the provider opened `/dev/video10` and only rejected the stream's `YU12` (`I420`) pixel format (`ExtCamDev@3.4: trimSupportedFormats: input format list is empty!`), confirming the bind mount and permissions are working end-to-end.

## Persistence Notes

- Because `/var/lib/waydroid/lxc/waydroid/config_nodes` now includes the `optional` bind-mount entry for `/dev/video10`, Waydroid will continue to mount `/dev/video10` on future container starts as long as `/dev/video10` exists on the host before the container starts—and will still boot cleanly if `/dev/video10` is absent.
- If a different `/dev/videoN` index is added later, re-run `sudo waydroid upgrade --offline` while that device exists on the host so `config_nodes` includes it.
