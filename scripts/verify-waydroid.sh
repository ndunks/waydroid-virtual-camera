#!/usr/bin/env bash
set -uo pipefail

camera_dump=$(sudo waydroid shell -- dumpsys media.camera 2>&1)
provider_log=$(sudo waydroid shell -- logcat -d -t 500 2>/dev/null)

printf '%s\n' "$camera_dump" | grep -E \
    'Number of camera devices|Facing:|android.lens.facing|supportedHardwareLevel|availableFocalLengths|availableApertures|availableStreamConfigurations|Frames produced' \
    | head -160

camera_count=$(printf '%s\n' "$camera_dump" \
    | sed -n 's/.*Number of camera devices: \([0-9][0-9]*\).*/\1/p' \
    | tail -1)

status=0
if [[ $camera_count != 2 ]]; then
    printf 'Expected 2 cameras, found %s\n' "${camera_count:-unknown}" >&2
    status=1
fi

for required in 'Facing: Back' 'Facing: Front' '\[LIMITED \]' 'availableFocalLengths' 'availableApertures'; do
    if ! printf '%s\n' "$camera_dump" | grep -q "$required"; then
        printf 'Missing camera metadata marker: %s\n' "$required" >&2
        status=1
    fi
done

sudo waydroid shell -- sh -c \
    'grep NumVideoBuffers /vendor/etc/external_camera_config.xml'

errors=$(printf '%s\n' "$provider_log" \
    | grep -Ei 'CameraValidator|unable to build defaults|resolution .*not supported|VIDIOC_REQBUFS expected|failed to lockYCbCr|format coversion failed|GraphicBufferAllocator: Failed to allocate \((640 x 480|1280 x 720)\)' \
    | tail -80)
if [[ -n $errors ]]; then
    printf '\nRecent blocking camera diagnostics:\n%s\n' "$errors"
    status=1
fi

exit "$status"
