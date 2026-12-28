#!/bin/bash
# usage: build.sh WT OUT
# Compiles Trackpad Only's pure files with DuoPosture.swift and main.swift.
set -euo pipefail
WT=$1; OUT=$2
swiftc -O \
    "$WT/iOSClient/DuoPosture.swift" \
    "$WT/iOSClient/TrackpadOnlyLayout.swift" \
    "$WT/iOSClient/TrackpadOnlyMode.swift" \
    "$WT/iOSClient/LaptopWidgetLayout.swift" \
    "$WT/iOSClient/SwitcherHold.swift" \
    "$(dirname "$0")/main.swift" \
    -o "$OUT"
