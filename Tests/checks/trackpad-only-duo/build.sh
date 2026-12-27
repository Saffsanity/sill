#!/bin/bash
# usage: build.sh WT OUT
# Compiles DuoPosture.swift, TrackpadOnlyLayout.swift, TrackpadPalmGuard.swift, and main.swift.
set -euo pipefail
WT=$1; OUT=$2
swiftc -O \
    "$WT/iOSClient/DuoPosture.swift" \
    "$WT/iOSClient/TrackpadOnlyLayout.swift" \
    "$WT/iOSClient/TrackpadPalmGuard.swift" \
    "$(dirname "$0")/main.swift" \
    -o "$OUT"
