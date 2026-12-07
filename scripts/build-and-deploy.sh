#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ARTIFACT_NAME="android.hardware.camera.provider@2.7-external.so"
ARTIFACT="$ROOT_DIR/out/$ARTIFACT_NAME"
CAMERA_CONFIG="$ROOT_DIR/out/external_camera_config.xml"
GRALLOC_32="$ROOT_DIR/out/gralloc/x86/gralloc.default.so"
GRALLOC_64="$ROOT_DIR/out/gralloc/x86_64/gralloc.default.so"
OVERLAY_LIBRARY="/var/lib/waydroid/overlay/vendor/lib/$ARTIFACT_NAME"
OVERLAY_CAMERA_CONFIG="/var/lib/waydroid/overlay/vendor/etc/external_camera_config.xml"
OVERLAY_GRALLOC_32="/var/lib/waydroid/overlay/vendor/lib/hw/gralloc.default.so"
OVERLAY_GRALLOC_64="/var/lib/waydroid/overlay/vendor/lib64/hw/gralloc.default.so"
CMAKE="$ROOT_DIR/.toolchain/cmake/usr/bin/cmake"
CMAKE_LIB_DIR="$ROOT_DIR/.toolchain/cmake/usr/lib/x86_64-linux-gnu"
BUILD_DIR="$ROOT_DIR/out/build"
BUILD_ONLY=false

if [[ ${1:-} == "--build-only" ]]; then
    BUILD_ONLY=true
elif [[ $# -gt 0 ]]; then
    printf 'Usage: %s [--build-only]\n' "$0" >&2
    exit 2
fi

"$ROOT_DIR/scripts/setup-ndk.sh"
"$ROOT_DIR/scripts/setup-aosp-deps.sh"
"$ROOT_DIR/scripts/extract-vendor-libs.sh"
"$ROOT_DIR/scripts/prepare-external-camera-config.py"

LD_LIBRARY_PATH="$CMAKE_LIB_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
    "$CMAKE" \
    -S "$ROOT_DIR/hal" \
    -B "$BUILD_DIR" \
    -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$ROOT_DIR/.toolchain/android-ndk/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI=x86 \
    -DANDROID_PLATFORM=android-33
LD_LIBRARY_PATH="$CMAKE_LIB_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
    "$CMAKE" --build "$BUILD_DIR" --parallel "$(nproc)"

for abi in x86 x86_64; do
    gralloc_build_dir="$ROOT_DIR/out/build-gralloc-${abi}"
    LD_LIBRARY_PATH="$CMAKE_LIB_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
        "$CMAKE" \
        -S "$ROOT_DIR/gralloc" \
        -B "$gralloc_build_dir" \
        -G Ninja \
        -DCMAKE_TOOLCHAIN_FILE="$ROOT_DIR/.toolchain/android-ndk/build/cmake/android.toolchain.cmake" \
        -DANDROID_ABI="$abi" \
        -DANDROID_PLATFORM=android-33
    LD_LIBRARY_PATH="$CMAKE_LIB_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
        "$CMAKE" --build "$gralloc_build_dir" --parallel "$(nproc)"
done

file "$ARTIFACT" | grep -q 'ELF 32-bit LSB shared object, Intel i386'
if readelf -Ws "$ARTIFACT" | grep '__ndk1' >/dev/null; then
    printf 'Refusing to deploy a provider linked with the NDK-only libc++ ABI\n' >&2
    exit 1
fi

readelf -d "$ARTIFACT" | grep -q '\[android.hardware.camera.provider@2.7-external.so\]'
file "$GRALLOC_32" | grep -q 'ELF 32-bit LSB shared object, Intel i386'
file "$GRALLOC_64" | grep -q 'ELF 64-bit LSB shared object, x86-64'
readelf -Ws "$GRALLOC_32" | grep ' HMI$' >/dev/null
readelf -Ws "$GRALLOC_64" | grep ' HMI$' >/dev/null
printf 'Built %s\n' "$ARTIFACT"
file "$ARTIFACT" "$GRALLOC_32" "$GRALLOC_64"

if [[ $BUILD_ONLY == true ]]; then
    exit 0
fi

"$ROOT_DIR/scripts/configure-waydroid-gralloc.sh"
sudo install -D -o root -g root -m 0644 "$ARTIFACT" "$OVERLAY_LIBRARY"
sudo install -D -o root -g root -m 0644 "$CAMERA_CONFIG" "$OVERLAY_CAMERA_CONFIG"
sudo install -D -o root -g root -m 0644 "$GRALLOC_32" "$OVERLAY_GRALLOC_32"
sudo install -D -o root -g root -m 0644 "$GRALLOC_64" "$OVERLAY_GRALLOC_64"
waydroid session stop || true
sudo waydroid container stop || true
sudo waydroid container start
nohup waydroid session start >/tmp/waydroid-session.log 2>&1 </dev/null &

printf 'Installed provider, YUV gralloc, and camera config; restarted Waydroid\n'
