#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
VENDOR_IMAGE=${VENDOR_IMAGE:-/var/lib/waydroid/images/vendor.img}
SYSTEM_IMAGE=${SYSTEM_IMAGE:-/var/lib/waydroid/images/system.img}
OUTPUT_DIR=${OUTPUT_DIR:-"$ROOT_DIR/out/vendor-libs"}

vendor_libraries=(
    android.hardware.camera.common@1.0.so
    android.hardware.camera.device@1.0.so
    android.hardware.camera.device@3.2.so
    android.hardware.camera.device@3.3.so
    android.hardware.camera.device@3.4.so
    android.hardware.camera.device@3.5.so
    android.hardware.camera.device@3.6.so
    android.hardware.camera.provider@2.4.so
    android.hardware.camera.provider@2.5.so
    android.hardware.camera.provider@2.6.so
    android.hardware.camera.provider@2.7.so
    camera.device@3.4-external-impl.so
)

system_libraries=(
    libcamera_metadata.so
    libc++.so
    libcutils.so
    libhidlbase.so
    liblog.so
    libtinyxml2.so
    libutils.so
)

mkdir -p "$OUTPUT_DIR"
for library in "${vendor_libraries[@]}"; do
    destination="$OUTPUT_DIR/$library"
    if [[ -s "$destination" ]]; then
        continue
    fi
    /usr/sbin/debugfs "$VENDOR_IMAGE" -R "dump lib/$library $destination" >/dev/null 2>&1
    if [[ ! -s "$destination" ]]; then
        printf 'Failed to extract lib/%s from %s\n' "$library" "$VENDOR_IMAGE" >&2
        exit 1
    fi
done

for library in "${system_libraries[@]}"; do
    destination="$OUTPUT_DIR/$library"
    if [[ -s "$destination" ]]; then
        continue
    fi
    /usr/sbin/debugfs "$SYSTEM_IMAGE" -R "dump system/lib/$library $destination" >/dev/null 2>&1
    if [[ ! -s "$destination" ]]; then
        printf 'Failed to extract system/lib/%s from %s\n' "$library" "$SYSTEM_IMAGE" >&2
        exit 1
    fi
done

find "$OUTPUT_DIR" -maxdepth 1 -type f -name '*.so' -print0 \
    | xargs -0 file | grep -v 'ELF 32-bit LSB shared object, Intel i386' >/dev/null && {
        printf 'Vendor extraction contains a non-i386 shared object\n' >&2
        exit 1
    } || true

gralloc_libraries=(liblog.so libcutils.so)
for abi in x86 x86_64; do
    platform_lib_dir="$ROOT_DIR/out/system-libs/$abi"
    image_lib_dir=system/lib
    if [[ $abi == x86_64 ]]; then
        image_lib_dir=system/lib64
    fi
    mkdir -p "$platform_lib_dir"
    for library in "${gralloc_libraries[@]}"; do
        destination="$platform_lib_dir/$library"
        if [[ -s "$destination" ]]; then
            continue
        fi
        /usr/sbin/debugfs "$SYSTEM_IMAGE" \
            -R "dump $image_lib_dir/$library $destination" \
            >/dev/null 2>&1
        if [[ ! -s "$destination" ]]; then
            printf 'Failed to extract %s/%s from %s\n' \
                "$image_lib_dir" "$library" "$SYSTEM_IMAGE" >&2
            exit 1
        fi
    done
done

file "$ROOT_DIR/out/system-libs/x86/liblog.so" \
    | grep -q 'ELF 32-bit LSB shared object, Intel i386'
file "$ROOT_DIR/out/system-libs/x86_64/liblog.so" \
    | grep -q 'ELF 64-bit LSB shared object, x86-64'

library_count=$((${#vendor_libraries[@]} + ${#system_libraries[@]}))
printf 'Extracted %d 32-bit platform libraries into %s\n' "$library_count" "$OUTPUT_DIR"
printf 'Extracted dual-ABI gralloc link libraries into %s/out/system-libs\n' "$ROOT_DIR"
