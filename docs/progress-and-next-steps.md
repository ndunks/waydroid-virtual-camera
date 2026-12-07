# Waydroid Virtual Camera Progress & Next Steps

## Current Verified State (2026-12-06)

### 1. Host `/dev/video10` & Stream Pipeline
- Device: `/dev/video10` (`v4l2loopback`, major/minor `81, 0`, `exclusive_caps=Y`, Card type `Waydroid Camera`).
- **Format findings:**
  - `I420` (`YU12`) and `YUY2` (`YUYV`) were both rejected by Waydroid's `ExtCamDev@3.4` (`trimSupportedFormats: input format list is empty!` / `initSupportedFormatsLocked: cannot find suitable cropping type!`).
  - `strace` on `android.hardware.camera.provider@2.7-external-service` confirmed `VIDIOC_ENUM_FMT` returned `V4L2_PIX_FMT_YUYV` and `ExtCamDev@3.4` stopped before calling `VIDIOC_ENUM_FRAMESIZES`.
  - GStreamer `jpegenc ! v4l2sink` failed caps negotiation (`not-negotiated (-4)`).
  - `ffmpeg` MJPG works and is currently the verified host feed:
    ```bash
    sudo nohup ffmpeg -re -f lavfi -i testsrc2=size=1280x720:rate=30 -c:v mjpeg -q:v 5 -f v4l2 /dev/video10 >/tmp/ffmpeg-video10.log 2>&1 </dev/null &
    ```
  - `v4l2-ctl -d /dev/video10 --list-formats-ext` reports:
    - `MJPG` (Motion-JPEG, compressed), `1280x720` @ `30.000 fps`.

### 2. Android Camera Enumeration (`dumpsys media.camera`)
- `android.hardware.camera.provider@2.7-external-service` now initializes `/dev/video10` cleanly with no format errors:
  - `Number of camera devices: 1` (`Device 0 maps to "110"`, `device@3.4/external/110`)
  - `API1 info`: `Facing: Front`, `Orientation: 0`
  - `API2 characteristics`:
    - `android.info.supportedHardwareLevel`: `EXTERNAL`
    - `android.lens.facing`: `EXTERNAL`
    - `android.scaler.availableStreamConfigurations`: `1280x720 OUTPUT` for formats `33` (`JPEG`), `35` (`YUV_420_888`), `34` (`IMPLEMENTATION_DEFINED`)
    - `android.control.aeAvailableTargetFpsRanges`: `[15, 30]`

### 3. App-Level Behavior Observed (`org.lineageos.aperture`)
- **Photo mode:** Preview is blank black.
- **Video mode:** UI reports video recording is unsupported / crashes.
- **Root cause in `logcat`:** Aperture uses **CameraX**, which failed before ever opening camera `110` (`Active Camera Clients: []`):
  - `CameraValidator: Camera LensFacing verification failed, existing cameras: [Camera@e82c535[id=110]]`
  - `IllegalArgumentException: No available camera can be found`
  - Crash on switching mode: `IllegalStateException: The selected camera does not support the enabled use cases` (`No available output size is found for androidx.camera.core.impl.PreviewConfig`).
  - CameraX's default `CameraSelector` / `CameraValidator` requires `LENS_FACING_BACK` or `LENS_FACING_FRONT` and rejects `LENS_FACING_EXTERNAL`.

---

## Best Approach to Make the Camera Work Inside Waydroid

### Step 1 (Immediate Check): Verify Frame Delivery via a Non-CameraX App
Before modifying any Android/HAL binaries, confirm that `device@3.4/external/110` can actually open, decode `MJPG`, and render frames end-to-end:
- Test with an app that uses **Camera1** (`API1`, where `110` already reports `Facing: Front`) or **Camera2** without CameraX's `LensFacing` filter (for example **Open Camera**, **WhatsApp**, or a minimal Camera2 test app).
- Verify active streaming while the app is open:
  ```bash
  sudo waydroid shell -- dumpsys media.camera | grep -A 25 "Active Camera Clients:"
  sudo waydroid shell -- logcat -d | grep -iE "ExtCam|CamPrvdr|CameraService|Camera3|110" | tail -n 50
  ```
- **What this tells us:** Whether the current `ExtCamDev@3.4` + `MJPG` path already decodes and renders frames cleanly, or if there are also gralloc/libjpeg/buffer issues in `ExtCamDev@3.4`.

### Step 2 (Recommended Long-Term Fix): Expose Virtual Camera as `FRONT` / `BACK`
Most modern Android apps (including Aperture, CameraX-based apps, and many verification/video apps) ignore or fail on `android.lens.facing = EXTERNAL`.

To make the camera work across **all** Android apps (Photo + Video + CameraX):
1. **Use Waydroid's `/var/lib/waydroid/overlay/`** (preserves the base vendor image and user data, and survives cleanly without editing host `/usr/lib/waydroid` scripts).
2. **Replace/patch `ExtCamDev@3.4` (`camera.device@3.4-external-impl.so`) or provide a custom Camera HAL (`ICameraProvider`):**
   - Report `ANDROID_LENS_FACING_FRONT` (or `BACK`) instead of `ANDROID_LENS_FACING_EXTERNAL`.
   - Report `ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL_LIMITED` (or `FULL`) instead of `EXTERNAL` if apps check hardware level.
   - Advertise standard output sizes/streams (e.g., `1280x720`, `640x480`) for `Preview`, `ImageCapture`, and `VideoCapture` (`YUV_420_888`, `IMPLEMENTATION_DEFINED`, `JPEG`) so CameraX `VideoCapture` + `Preview` binds cleanly.

### Decision Summary
- **Short-term / quickest verification:** Test Step 1 with a Camera1/Camera2 app (e.g. Open Camera or WhatsApp) while the `ffmpeg` `MJPG` stream is running on `/dev/video10`.
- **Best full-compatibility solution:** Build or deploy a patched `camera.device@3.4-external-impl.so` (or custom virtual camera HAL) via `/var/lib/waydroid/overlay/vendor/` that maps `/dev/video10` to `LENS_FACING_FRONT` / `LENS_FACING_BACK` instead of `LENS_FACING_EXTERNAL`.
