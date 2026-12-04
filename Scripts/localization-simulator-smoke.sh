#!/bin/bash
# Capture simplified Chinese settings on an iPhone and an iPad using the DEBUG harness.
set -euo pipefail
app="${1:?Path to a simulator Sill.app is required}"
out="${2:?Screenshot output directory is required}"
mkdir -p "$out"
bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"
devices="$(xcrun simctl list devices available --json)"
booted_here=
cleanup() {
    if [ -n "$booted_here" ]; then xcrun simctl shutdown "$booted_here" || true; fi
}
trap cleanup EXIT

for family in iPhone iPad; do
    device="$(python3 -c '
import json
import sys
family = sys.argv[1]
runtimes = json.load(sys.stdin)["devices"]
for runtime, devices in reversed(list(runtimes.items())):
    for device in devices:
        if device["isAvailable"] and device["name"].startswith(family):
            print(device["udid"], device["state"])
            sys.exit()
' "$family" <<< "$devices")"
    if [ -z "$device" ]; then
        echo "::warning::No available $family simulator. The $family UI smoke check was skipped."
        continue
    fi
    read -r udid state <<< "$device"
    if [ "$state" != Booted ]; then
        xcrun simctl boot "$udid"
        booted_here="$udid"
    fi
    xcrun simctl bootstatus "$udid" -b
    xcrun simctl install "$udid" "$app"
    layout=390x700
    if [ "$family" = iPad ]; then layout=700x900; fi
    for locale in en zh-Hans; do
        xcrun simctl launch --terminate-running-process "$udid" "$bundle_id" \
            -AppleLanguages "($locale)" -SillLayout "$layout" -SillSettings 1
        sleep 3
        xcrun simctl io "$udid" screenshot "$out/$family-$locale.png"
    done
    cleanup
    booted_here=
done
