#!/bin/bash
# Compile and exercise the shared Bluetooth trackpad transport without a radio or host.
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
swiftc "$root/Sources/StreamProtocol/Input.swift" "$root/Sources/StreamProtocol/TrackpadBluetooth.swift" \
    "$here/main.swift" -o "$out/check"
"$out/check"
