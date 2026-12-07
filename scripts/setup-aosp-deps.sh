#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
AOSP_TAG=${AOSP_TAG:-android-13.0.0_r1}
AOSP_DIR="$ROOT_DIR/.toolchain/aosp"
PACKAGE_DIR="$ROOT_DIR/.toolchain/packages"
HOST_DIR="$ROOT_DIR/.toolchain/hidl"
GENERATED_DIR="$ROOT_DIR/.toolchain/generated"

mkdir -p "$AOSP_DIR" "$PACKAGE_DIR" "$HOST_DIR"

clone_aosp_repository() {
    local url=$1
    local destination=$2
    if [[ -d "$destination/.git" ]]; then
        return
    fi
    mkdir -p "$(dirname "$destination")"
    git clone --depth 1 --branch "$AOSP_TAG" "$url" "$destination"
}

clone_aosp_repository \
    "https://android.googlesource.com/platform/hardware/interfaces" \
    "$AOSP_DIR/hardware/interfaces"
clone_aosp_repository \
    "https://android.googlesource.com/platform/hardware/libhardware" \
    "$AOSP_DIR/hardware/libhardware"
clone_aosp_repository \
    "https://android.googlesource.com/platform/system/libhidl" \
    "$AOSP_DIR/system/libhidl"
clone_aosp_repository \
    "https://android.googlesource.com/platform/system/libfmq" \
    "$AOSP_DIR/system/libfmq"
clone_aosp_repository \
    "https://android.googlesource.com/platform/system/libbase" \
    "$AOSP_DIR/system/libbase"
clone_aosp_repository \
    "https://android.googlesource.com/platform/system/media" \
    "$AOSP_DIR/system/media"

"$ROOT_DIR/scripts/patch-gralloc-yuv.py" \
    --source "$AOSP_DIR/hardware/libhardware/modules/gralloc/gralloc.cpp"

packages=(
    android-libbase
    android-libbase-dev
    android-libboringssl
    android-libcutils-dev
    android-liblog
    android-liblog-dev
    android-libutils-dev
    android-platform-frameworks-native-headers
    android-platform-system-core-headers
    hidl-gen
    libjsoncpp26
    librhash1
    libtinyxml2-dev
)

cd "$PACKAGE_DIR"
apt download "${packages[@]}" >/dev/null
for package in *.deb; do
    dpkg-deb -x "$package" "$HOST_DIR"
done
cd "$ROOT_DIR"

if [[ ! -x "$ROOT_DIR/.toolchain/cmake/usr/bin/cmake" ]]; then
    cd "$PACKAGE_DIR"
    apt download cmake cmake-data >/dev/null
    for package in cmake_*.deb cmake-data_*.deb; do
        dpkg-deb -x "$package" "$ROOT_DIR/.toolchain/cmake"
    done
    cd "$ROOT_DIR"
fi

export LD_LIBRARY_PATH="$HOST_DIR/usr/lib/x86_64-linux-gnu/android:$HOST_DIR/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
HIDL_GEN="$HOST_DIR/usr/bin/hidl-gen"
"$HIDL_GEN" -h >/dev/null 2>&1 || true

interfaces=(
    android.hidl.base@1.0
    android.hidl.manager@1.0
    android.hidl.manager@1.1
    android.hidl.manager@1.2
    android.hidl.memory@1.0
    android.hidl.allocator@1.0
    android.hidl.safe_union@1.0
    android.hardware.camera.common@1.0
    android.hardware.camera.metadata@3.2
    android.hardware.camera.metadata@3.3
    android.hardware.camera.metadata@3.4
    android.hardware.camera.metadata@3.5
    android.hardware.camera.metadata@3.6
    android.hardware.camera.metadata@3.7
    android.hardware.camera.device@1.0
    android.hardware.camera.device@3.2
    android.hardware.camera.device@3.3
    android.hardware.camera.device@3.4
    android.hardware.camera.device@3.5
    android.hardware.camera.device@3.6
    android.hardware.camera.device@3.7
    android.hardware.camera.provider@2.4
    android.hardware.camera.provider@2.5
    android.hardware.camera.provider@2.6
    android.hardware.camera.provider@2.7
    android.hardware.graphics.common@1.0
    android.hardware.graphics.common@1.1
    android.hardware.graphics.common@1.2
    android.hardware.graphics.mapper@2.0
    android.hardware.graphics.mapper@3.0
    android.hardware.graphics.mapper@4.0
)

mkdir -p "$GENERATED_DIR"
for interface in "${interfaces[@]}"; do
    "$HIDL_GEN" \
        -p "$AOSP_DIR" \
        -o "$GENERATED_DIR" \
        -L c++-headers \
        -r android.hardware:"$AOSP_DIR/hardware/interfaces" \
        -r android.hidl:"$AOSP_DIR/system/libhidl/transport" \
        -R \
        "$interface"
done

printf 'Generated %s HIDL header files for Android 13\n' \
    "$(find "$GENERATED_DIR" -type f | wc -l)"
