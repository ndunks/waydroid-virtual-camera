#!/usr/bin/env bash
set -euo pipefail

WAYDROID_PROPS=(
    /var/lib/waydroid/waydroid_base.prop
    /var/lib/waydroid/waydroid.prop
)

for property_file in "${WAYDROID_PROPS[@]}"; do
    if [[ ! -f "$property_file" ]]; then
        printf 'Missing Waydroid property file: %s\n' "$property_file" >&2
        exit 1
    fi
    sudo sed -i \
        -e 's/^ro\.hardware\.gralloc=.*/ro.hardware.gralloc=default/' \
        -e 's/^ro\.hardware\.egl=.*/ro.hardware.egl=swiftshader/' \
        "$property_file"
    grep -q '^ro\.hardware\.gralloc=default$' "$property_file"
    grep -q '^ro\.hardware\.egl=swiftshader$' "$property_file"
done

printf 'Restored Waydroid default Gralloc and SwiftShader EGL\n'
