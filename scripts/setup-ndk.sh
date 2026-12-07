#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
NDK_VERSION=${NDK_VERSION:-r27c}
NDK_DIR=${NDK_DIR:-"$ROOT_DIR/.toolchain/android-ndk"}
ARCHIVE="android-ndk-${NDK_VERSION}-linux.zip"
DOWNLOAD_URL="https://dl.google.com/android/repository/${ARCHIVE}"
ARCHIVE_PATH="$ROOT_DIR/.toolchain/downloads/$ARCHIVE"

mkdir -p "$ROOT_DIR/.toolchain/downloads"

if [[ ! -x "$NDK_DIR/toolchains/llvm/prebuilt/linux-x86_64/bin/i686-linux-android33-clang++" ]]; then
    if [[ ! -f "$ARCHIVE_PATH" ]]; then
        curl --fail --location --retry 3 --output "$ARCHIVE_PATH" "$DOWNLOAD_URL"
    fi

    unzip -q "$ARCHIVE_PATH" -d "$ROOT_DIR/.toolchain"
    extracted_dir="$ROOT_DIR/.toolchain/android-ndk-${NDK_VERSION}"
    rm -rf "$NDK_DIR"
    mv "$extracted_dir" "$NDK_DIR"
fi

libcpp_config="$NDK_DIR/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/include/c++/v1/__config_site"
sed -i 's/^#define _LIBCPP_ABI_NAMESPACE __ndk1$/#define _LIBCPP_ABI_NAMESPACE __1/' \
    "$libcpp_config"
grep -q '^#define _LIBCPP_ABI_NAMESPACE __1$' "$libcpp_config"

compiler="$NDK_DIR/toolchains/llvm/prebuilt/linux-x86_64/bin/i686-linux-android33-clang++"
"$compiler" -x c++ -std=c++17 -fsyntax-only - <<'CPP'
static_assert(__cplusplus >= 201703L);
int main() { return 0; }
CPP

printf 'Android NDK ready: %s\n' "$NDK_VERSION"
"$compiler" --version | head -n 1
