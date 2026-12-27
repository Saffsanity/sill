#!/bin/bash
# Builds feed (feed.swift's header says what it is) into .build/frame-check: the wire (Sources/StreamProtocol) and the
# device's CameraEncoder compiled with it as one module. Heavy: run it inside the heavy lock.
#   Scripts/frame-check/build.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="$root/.build/frame-check"
mkdir -p "$out/src"
rm -f "$out/src/"*.swift
for f in "$root"/Sources/StreamProtocol/*.swift "$root/iOSClient/CameraEncoder.swift"; do
    grep -v '^import StreamProtocol$' "$f" > "$out/src/$(basename "$f")"
done
cp "$root/Scripts/frame-check/feed.swift" "$out/src/main.swift"
swiftc -O "$out/src/"*.swift -o "$out/feed"
echo "$out/feed"
