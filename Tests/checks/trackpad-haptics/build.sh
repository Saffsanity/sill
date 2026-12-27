#!/bin/bash
# usage: build.sh ROOT OUT
# Compiles iOSClient/TrackpadHapticPolicy.swift with this check's main.swift.
set -euo pipefail
ROOT=$1
OUT=$2
here="$(cd "$(dirname "$0")" && pwd)"
swiftc -O "$ROOT/iOSClient/TrackpadHapticPolicy.swift" "$here/main.swift" -o "$OUT"
