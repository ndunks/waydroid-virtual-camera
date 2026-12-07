# Prompt: Build a Custom Native Camera HAL for Waydroid (Option A)

## Objective
Build a custom 32-bit x86 (`i686-linux-android33`) native Android Camera HAL in `hal/` that reads frames from `/dev/video10` (`v4l2loopback`) and exposes **two** standard internal cameras (`"0"` = `BACK`, `"1"` = `FRONT`) via Waydroid's `/var/lib/waydroid/overlay/vendor/` overlay, so all Android apps (Camera1, Camera2, CameraX, LineageOS Aperture, Open Camera, WhatsApp) work without `EXTERNAL` camera rejections.

---

## Verified Environment & Constraints

- **Host:** Linux `x86_64`, `/dev/video10` (`v4l2loopback`, major/minor `81, 0`, `exclusive_caps=Y`).
- **Waydroid Container:** Android 13 (API 33), `Vendor type: MAINLINE`, `waydroid_x86_64`.
- **Important ABI Note:** All camera HAL binaries in `/vendor/lib/` and `/vendor/bin/hw/` inside `vendor.img` are **32-bit x86 (`ELF 32-bit LSB, Intel i386, Android 33`)**. Do **not** build `x86_64` binaries for `/vendor/lib/` or `/vendor/bin/hw/android.hardware.camera.provider@2.7-external-service`.
- **Current VINTF & Init Service Setup (already in `vendor.img`):**
  - Init RC: `/vendor/etc/init/android.hardware.camera.provider@2.7-external-service.rc`
  - Service: `vendor.camera-provider-2-7-ext` -> `/vendor/bin/hw/android.hardware.camera.provider@2.7-external-service`
  - HIDL Interfaces & Instance:
    - `android.hardware.camera.provider@2.4::ICameraProvider` (`external/0`)
    - `android.hardware.camera.provider@2.5::ICameraProvider` (`external/0`)
    - `android.hardware.camera.provider@2.6::ICameraProvider` (`external/0`)
    - `android.hardware.camera.provider@2.7::ICameraProvider` (`external/0`)
  - Declared hardware permissions in `/vendor/etc/permissions/`:
    - `android.hardware.camera.front.xml`
    - `android.hardware.camera.full.xml`
    - `android.hardware.camera.flash-autofocus.xml`
    - `android.hardware.camera.raw.xml`
- **Why AOSP `ExtCamDev@3.4` Failed (Do Not Repeat):**
  1. `ExtCamDev@3.4` rejects `YUYV`/`YU12` in `trimSupportedFormats()` and `v4l2loopback` `sizeimage = w*h*4` in `configureV4l2StreamLocked()`.
  2. Binary-patching `ExtCamDev@3.4` still fails Camera1 (`Camera2Client: unable to build defaults: Invalid argument (-22)`) and CameraX (`NullPointerException: The focal lengths can not be empty`, plus `CameraValidator` requires both `BACK` and `FRONT` cameras).

---

## Architecture Requirements

1. **Deployment Target (Overlay Only — Never Edit `vendor.img`):**
   - Replace either:
     - `/var/lib/waydroid/overlay/vendor/bin/hw/android.hardware.camera.provider@2.7-external-service` (custom standalone HIDL/vendor service binary implementing `ICameraProvider@2.7` + `ICameraDevice@3.4+` + `ICameraDeviceSession@3.4+`), **OR**
     - `/var/lib/waydroid/overlay/vendor/lib/android.hardware.camera.provider@2.7-external.so` (implementing `HIDL_FETCH_ICameraProvider` loaded by the existing service).
   - Keep the existing `external/0` VINTF instance name so no `manifest.xml` or `.rc` edits are required (or add an overlay `.rc` + `manifest` if introducing a separate service).

2. **Virtual Cameras Exposed:**
   - Expose **2 cameras** (`"device@3.4/internal/0"` or `"device@3.4/external/0"` and `".../1"`, or standard `"0"` and `"1"`):
     - Camera `"0"`: `ANDROID_LENS_FACING_BACK` (`1`)
     - Camera `"1"`: `ANDROID_LENS_FACING_FRONT` (`0`)
   - Set `ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL` to `ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL_LIMITED` (`0`).
   - Populate all required Camera1 + Camera2 + CameraX static metadata keys:
     - `ANDROID_LENS_INFO_AVAILABLE_FOCAL_LENGTHS` (e.g. `{3.5f}`)
     - `ANDROID_LENS_INFO_AVAILABLE_APERTURES` (e.g. `{2.0f}`)
     - `ANDROID_SENSOR_INFO_PHYSICAL_SIZE` (e.g. `{4.8f, 3.6f}`)
     - `ANDROID_SENSOR_INFO_PIXEL_ARRAY_SIZE` / `ACTIVE_ARRAY_SIZE` (`1280x720`)
     - `ANDROID_SENSOR_ORIENTATION` (`0`)
     - `ANDROID_SCALER_AVAILABLE_STREAM_CONFIGURATIONS` for `1280x720` and `640x480` (`OUTPUT`) across:
       - `HAL_PIXEL_FORMAT_IMPLEMENTATION_DEFINED` (`34`)
       - `HAL_PIXEL_FORMAT_YCbCr_420_888` (`35`)
       - `HAL_PIXEL_FORMAT_BLOB` (`33`, JPEG)
     - `ANDROID_SCALER_AVAILABLE_MIN_FRAME_DURATIONS` & `STALL_DURATIONS`
     - `ANDROID_CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES` (`[15, 30]`, `[30, 30]`)
     - `ANDROID_REQUEST_AVAILABLE_CAPABILITIES` (`BACKWARD_COMPATIBLE`)
     - Complete `constructDefaultRequestSettings()` templates (`PREVIEW`, `STILL_CAPTURE`, `VIDEO_RECORD`, `VIDEO_SNAPSHOT`, `ZERO_SHUTTER_LAG`, `MANUAL`).

3. **V4L2 Input & Frame Pipeline:**
   - Open `/dev/video10` non-blocking (`VIDIOC_QUERYCAP`, `VIDIOC_S_FMT`, `VIDIOC_REQBUFS` MMAP, `VIDIOC_STREAMON`, `poll()` + `VIDIOC_DQBUF`/`VIDIOC_QBUF`).
   - Support `V4L2_PIX_FMT_YUYV` (preferred, zero-decode) and/or `V4L2_PIX_FMT_MJPEG`.
   - Convert/scale incoming frames into Android `GraphicBuffer` / `native_handle_t` via `IMapper@4.0` (or `@3.0` / `@2.0`) for `YCbCr_420_888` / `RGBA_8888` / `BLOB` (JPEG via `libjpeg` or `libyuv`).
   - Gracefully output a fallback test pattern if `/dev/video10` is temporarily idle or unavailable so `CameraService` never disconnects.

---

## Implementation Steps

1. **Toolchain Setup (`scripts/setup-ndk.sh`):**
   - Download and extract the Linux `x86_64` Android NDK (e.g., r26d or r27c) into `.toolchain/android-ndk` (gitignored).
   - Verify `i686-linux-android33-clang++` works.
   - Extract any needed vendor shared libraries from `/var/lib/waydroid/images/vendor.img` via `/usr/sbin/debugfs` into `out/vendor-libs/` for link-time resolution (`libhidlbase.so`, `libcamera_metadata.so`, `liblog.so`, `libcutils.so`, `libutils.so`, `android.hardware.camera.provider@2.7.so`, `android.hardware.camera.device@3.4.so`, `android.hardware.graphics.mapper@4.0.so`, `libfmq.so`, `libsync.so`, `libyuv.so`, `libjpeg.so`).

2. **HAL Implementation (`hal/`):**
   - Implement the C++20/C++17 Camera Provider, Camera Device, Camera Device Session, V4L2 capture thread, and metadata builder in `hal/src/` and `hal/include/`.
   - Configure `hal/CMakeLists.txt` for `ANDROID_ABI=x86`, `ANDROID_PLATFORM=android-33`.

3. **Build & Deploy Script (`scripts/build-and-deploy.sh`):**
   - Build the 32-bit x86 binary/library into `out/`.
   - Verify `file` output is `ELF 32-bit LSB ... Intel i386`.
   - Install to `/var/lib/waydroid/overlay/vendor/...` (`0644` for `.so`, `0755` for bin, `root:root`).
   - Restart Waydroid container cleanly (`waydroid session stop && sudo waydroid container stop && sudo waydroid container start`) and start session.

4. **End-to-End Verification:**
   - Confirm `sudo waydroid shell -- dumpsys media.camera` shows `Number of camera devices: 2` (`BACK` + `FRONT`, `LIMITED`), valid `focalLengths`, and `availableStreamConfigurations`.
   - Launch `net.sourceforge.opencamera` and `org.lineageos.aperture` and verify:
     - `Active Camera Clients` shows an open client.
     - `logcat` shows zero `CameraValidator` / `Camera2Client` / `ExtCam` errors and frames are delivered to preview and video recording.
