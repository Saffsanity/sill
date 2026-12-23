#!/bin/bash
# Builds the latency test's Mac tools (docs/latency-plan.md) into .build/latency:
#   Scripts/latency/build.sh codewindow    the window with the code, the one tool a measurement needs
#   Scripts/latency/build.sh survive       TEST ONLY: the code through the software encoder and back
#   Scripts/latency/build.sh feed          TEST ONLY: a stand-in Mac on loopback that draws the code live
#   Scripts/latency/build.sh               all three (run it inside the heavy lock)
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
here="$root/Scripts/latency"
out="$root/.build/latency"
mkdir -p "$out"
for tool in ${1:-codewindow survive feed}; do
    src="$out/src-$tool"
    rm -rf "$src"; mkdir -p "$src"
    cp "$here/$tool.swift" "$src/main.swift"
    cp "$root/Sources/StreamProtocol/LatencyCode.swift" "$src/"
    if [ "$tool" != codewindow ]; then     # the wire and the device's own encoder, one module with them
        for f in "$root"/Sources/StreamProtocol/*.swift "$root/iOSClient/CameraEncoder.swift"; do
            grep -v '^import StreamProtocol$' "$f" > "$src/$(basename "$f")"
        done
    fi
    swiftc -O -D DEBUG -suppress-warnings "$src/"*.swift -o "$out/$tool"
    echo "$out/$tool"
done
