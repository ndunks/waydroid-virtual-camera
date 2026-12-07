#!/usr/bin/env bash
set -euo pipefail

CONFIG=/var/lib/waydroid/waydroid.cfg
CONFIG_BACKUP=/var/lib/waydroid/waydroid.cfg.pre-tablet-profile
BASE_PROPS=/var/lib/waydroid/waydroid_base.prop
BASE_PROPS_BACKUP=/var/lib/waydroid/waydroid_base.prop.pre-tablet-profile
DISPLAY_BACKUP=/var/lib/waydroid/waydroid-display.prop.pre-tablet-profile
WIDTH=1280
HEIGHT=800
DENSITY=160

if [[ ${1:-} == "--restore" ]]; then
    if [[ ! -f "$CONFIG_BACKUP" || ! -f "$BASE_PROPS_BACKUP" || ! -f "$DISPLAY_BACKUP" ]]; then
        printf 'Incomplete tablet-profile backup in /var/lib/waydroid\n' >&2
        exit 1
    fi
    sudo install -o root -g root -m 0644 "$CONFIG_BACKUP" "$CONFIG"
    sudo install -o root -g root -m 0644 "$BASE_PROPS_BACKUP" "$BASE_PROPS"
    original_width=$(sudo awk -F= '/^persist\.waydroid\.width=/{ print $2 }' "$DISPLAY_BACKUP")
    original_height=$(sudo awk -F= '/^persist\.waydroid\.height=/{ print $2 }' "$DISPLAY_BACKUP")
    sudo waydroid shell -- setprop persist.waydroid.width "$original_width"
    sudo waydroid shell -- setprop persist.waydroid.height "$original_height"
    printf 'Restored Waydroid configuration, base properties, and host display size\n'
else
    if [[ $# -gt 0 ]]; then
        printf 'Usage: %s [--restore]\n' "$0" >&2
        exit 2
    fi
    if [[ ! -f "$CONFIG" || ! -f "$BASE_PROPS" ]]; then
        printf 'Missing Waydroid configuration or base properties in /var/lib/waydroid\n' >&2
        exit 1
    fi
    if [[ ! -f "$CONFIG_BACKUP" ]]; then
        sudo install -o root -g root -m 0644 "$CONFIG" "$CONFIG_BACKUP"
    fi
    if [[ ! -f "$BASE_PROPS_BACKUP" ]]; then
        sudo install -o root -g root -m 0644 "$BASE_PROPS" "$BASE_PROPS_BACKUP"
    fi
    if [[ ! -f "$DISPLAY_BACKUP" ]]; then
        temp_display=$(mktemp)
        current_width=$(sudo waydroid shell -- getprop persist.waydroid.width)
        current_height=$(sudo waydroid shell -- getprop persist.waydroid.height)
        printf 'persist.waydroid.width=%s\npersist.waydroid.height=%s\n' \
            "$current_width" "$current_height" >"$temp_display"
        sudo install -o root -g root -m 0644 "$temp_display" "$DISPLAY_BACKUP"
        rm -f "$temp_display"
    fi

    temp_config=$(mktemp)
    sudo awk '
        BEGIN { in_properties = 0 }
        /^\[properties\][[:space:]]*$/ {
            in_properties = 1
            print
            print "ro.product.brand = lenovo"
            print "ro.product.manufacturer = LENOVO"
            print "ro.product.model = Yoga Book YB1-X90F"
            print "ro.product.device = YB1-X90F"
            print "ro.product.name = YB1_X90F"
            print "ro.product.board = cherrytrail"
            print "ro.build.product = YB1-X90F"
            print "ro.build.characteristics = tablet"
            print "ro.build.type = user"
            print "ro.build.tags = release-keys"
            print "persist.waydroid.width = 1280"
            print "persist.waydroid.height = 800"
            next
        }
        /^\[/ {
            in_properties = 0
        }
        !in_properties { print }
    ' "$CONFIG" >"$temp_config"
    sudo install -o root -g root -m 0644 "$temp_config" "$CONFIG"
    rm -f "$temp_config"

    temp_profile=$(mktemp)
    printf '%s\n' \
        'ro.product.brand=lenovo' \
        'ro.product.manufacturer=LENOVO' \
        'ro.product.model=Yoga Book YB1-X90F' \
        'ro.product.device=YB1-X90F' \
        'ro.product.name=YB1_X90F' \
        'ro.product.board=cherrytrail' \
        'ro.build.product=YB1-X90F' \
        'ro.build.characteristics=tablet' \
        'ro.build.type=user' \
        'ro.build.tags=release-keys' \
        'persist.waydroid.width=1280' \
        'persist.waydroid.height=800' >"$temp_profile"
    temp_props=$(mktemp)
    sudo awk '
        NR == FNR {
            key = substr($0, 1, index($0, "=") - 1)
            profile_keys[key] = 1
            profile[++profile_count] = $0
            next
        }
        {
            key = substr($0, 1, index($0, "=") - 1)
            if (!(key in profile_keys)) {
                print
            }
        }
        END {
            for (profile_index = 1; profile_index <= profile_count; profile_index++) {
                print profile[profile_index]
            }
        }
    ' "$temp_profile" "$BASE_PROPS" >"$temp_props"
    sudo install -o root -g root -m 0644 "$temp_props" "$BASE_PROPS"
    rm -f "$temp_profile" "$temp_props"
    sudo waydroid shell -- setprop persist.waydroid.width "$WIDTH"
    sudo waydroid shell -- setprop persist.waydroid.height "$HEIGHT"
    sudo waydroid shell -- setprop persist.waydroid.multi_windows false
    printf 'Configured Lenovo Yoga Book YB1-X90F tablet identity and landscape host window\n'
fi

waydroid session stop >/dev/null 2>&1 || true
sudo waydroid container stop >/dev/null 2>&1 || true
sudo waydroid container start
nohup waydroid session start >/tmp/waydroid-session.log 2>&1 </dev/null &

for _ in {1..300}; do
    if sudo waydroid shell -- true >/dev/null 2>&1 && \
        sudo waydroid shell -- service check window 2>/dev/null | grep -q '^Service window: found$'; then
        break
    fi
done
if ! sudo waydroid shell -- service check window 2>/dev/null | grep -q '^Service window: found$'; then
    printf 'Waydroid Window Manager did not become ready\n' >&2
    exit 1
fi

if [[ ${1:-} == "--restore" ]]; then
    sudo waydroid shell -- wm size reset
    sudo waydroid shell -- wm density reset
else
    sudo waydroid shell -- wm size "${WIDTH}x${HEIGHT}"
    sudo waydroid shell -- wm density "$DENSITY"
fi

sudo waydroid shell -- getprop | grep -E \
    '^\[ro\.(product\.(brand|manufacturer|model|device|name|board)|build\.(product|characteristics|fingerprint))\]' \
    | sort
sudo waydroid shell -- wm size
sudo waydroid shell -- wm density
printf '\nPlay Store: clear its storage, reopen it, and check TikTok again.\n'
