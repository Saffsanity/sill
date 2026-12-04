#!/bin/bash
# Capture English and simplified Chinese settings with the DEBUG layout harness.
set -euo pipefail
app="${1:?Path to a simulator Sill.app is required}"
out="${2:?Screenshot output directory is required}"
mkdir -p "$out"
bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"
devices="$(xcrun simctl list devices available --json)"
booted_here=
cleanup() {
    if [ -n "$booted_here" ]; then
        xcrun simctl shutdown "$booted_here" || true
        booted_here=
    fi
}
trap cleanup EXIT

simctl() {
    local status
    xcrun simctl "$@" && return
    status=$?
    printf '::error::Simulator command %s failed with status %s (%s).\n' "$1" "$status" "$family" >&2
    return "$status"
}

capture() {
    local udid="$1" state="$2" locale
    if [ "$state" != Booted ]; then
        simctl bootstatus "$udid" -b || return
        booted_here="$udid"
    fi
    simctl install "$udid" "$app" || return
    for locale in en zh-Hans; do
        xcrun simctl terminate "$udid" "$bundle_id" 2>/dev/null || true
        simctl launch "$udid" "$bundle_id" -AppleLanguages "($locale)" -SillLayout "$layout" -SillSettings 1 || return
        sleep 3
        simctl io "$udid" screenshot "$out/$family-$locale.png" || return
    done
}

failed=0
for family in iPhone iPad; do
    candidates="$(python3 -c '
import json
import sys

family = sys.argv[1]
runtimes = json.load(sys.stdin)["devices"]
devices = [
    device
    for entries in runtimes.values()
    for device in entries
    if device["isAvailable"] and device["name"].startswith(family)
]
devices.sort(key=lambda device: (device["state"] != "Booted", "Duo" in device["name"]))
for device in devices[:2]:
    print(device["udid"], device["state"])
' "$family" <<< "$devices")"
    if [ -z "$candidates" ]; then
        echo "::warning::No available $family simulator. The $family UI smoke check was skipped."
        continue
    fi

    layout=390x650
    if [ "$family" = iPad ]; then layout=700x900; fi
    passed=0
    while read -r udid state; do
        if capture "$udid" "$state"; then
            passed=1
            cleanup
            break
        fi
        cleanup
    done <<< "$candidates"

    if [ "$passed" -eq 0 ]; then failed=1; fi
done
exit "$failed"
