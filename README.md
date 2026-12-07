# Waydroid Virtual Camera

Exposes a host `/dev/video10` (`v4l2loopback`) stream as two standard Waydroid cameras.

The provider is a 32-bit Android 13 HIDL replacement for
`android.hardware.camera.provider@2.7-external.so`. It delegates frame capture,
JPEG creation, and buffer conversion to AOSP's `ExtCamDev@3.4` implementation while
publishing camera `0` as `BACK` and camera `1` as `FRONT` with `LIMITED` metadata.

Waydroid's stock `gralloc.default` accepts RGB buffers but rejects camera YUV
formats. The build also supplies 32-bit and 64-bit versions of that ashmem gralloc
module with YUV allocation and `lockYCbCr` layout support.

## Build And Deploy

Start an MJPEG producer on the host, for example:

```bash
v4l2-ctl -d /dev/video10 --set-fmt-video-out=width=640,height=480,pixelformat=MJPG
sudo ffmpeg -re -f lavfi -i testsrc2=size=640x480:rate=30 \
    -c:v mjpeg -q:v 5 -f v4l2 /dev/video10
```

Then run:

```bash
scripts/build-and-deploy.sh
scripts/verify-waydroid.sh
```

Use `scripts/build-and-deploy.sh --build-only` to build and validate all Android
artifacts without changing the Waydroid overlay.

Deployment is overlay-only. It installs:

- `/var/lib/waydroid/overlay/vendor/lib/android.hardware.camera.provider@2.7-external.so`
- `/var/lib/waydroid/overlay/vendor/lib/hw/gralloc.default.so`
- `/var/lib/waydroid/overlay/vendor/lib64/hw/gralloc.default.so`
- `/var/lib/waydroid/overlay/vendor/etc/external_camera_config.xml`

The external-camera XML requests two V4L2 MMAP buffers, matching v4l2loopback.
Waydroid's stock host properties are kept on `gralloc=default` and
SwiftShader/ANGLE display rendering.

## Documentation

- [docs/option-a-custom-hal-prompt.md](docs/option-a-custom-hal-prompt.md) - Original architecture specification.
- [docs/how-video10-was-mounted.md](docs/how-video10-was-mounted.md) - Host V4L2 device mount into the LXC container.
- [docs/progress-and-next-steps.md](docs/progress-and-next-steps.md) - Runtime findings from the stock external camera path.
- [hal/CMakeLists.txt](hal/CMakeLists.txt) - Camera provider build.
- [gralloc/CMakeLists.txt](gralloc/CMakeLists.txt) - Dual-ABI YUV-capable ashmem gralloc build.
