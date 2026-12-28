#!/bin/bash
# usage: build.sh ROOT OUT [TrackpadStroke.swift override] [TrackpadPalmGuard.swift override]
set -euo pipefail
ROOT=$1; OUT=$2
swiftc -O "${3:-$ROOT/iOSClient/TrackpadStroke.swift}" "${4:-$ROOT/iOSClient/TrackpadPalmGuard.swift}" "$(dirname "$0")/main.swift" -o "$OUT"
