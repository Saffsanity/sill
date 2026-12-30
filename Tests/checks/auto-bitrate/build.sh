#!/bin/bash
# usage: build.sh ROOT OUT [AutoBitrate.swift override]
# Compiles Sources/SillHost/AutoBitrate.swift with what it runs against here (LinkJudge, HomePacing, Backlog, the made-up link of TestLink) and
# StreamProtocol's HostSettings.swift (QualityPreset) as one module.
ROOT=$1; OUT=$2; T=$(mktemp -d)
cp "$ROOT/Sources/StreamProtocol/HostSettings.swift" "$T/"
for f in LinkJudge HomePacing Backlog TestLink; do sed '/^import StreamProtocol$/d' "$ROOT/Sources/SillHost/$f.swift" > "$T/$f.swift"; done
cp "${3:-$ROOT/Sources/SillHost/AutoBitrate.swift}" "$T/AutoBitrate.swift"
cp "$(dirname "$0")/link.swift" "$(dirname "$0")/main.swift" "$T/"
swiftc -O -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
