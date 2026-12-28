#!/bin/bash
# usage: build.sh ROOT OUT [AutoFrameRate.swift override]
# Compiles Sources/SillHost/AutoFrameRate.swift with LinkJudge.swift (their `import StreamProtocol` stripped) and StreamProtocol's
# HostSettings.swift (QualityPreset) as one module.
ROOT=$1; OUT=$2; T=$(mktemp -d)
cp "$ROOT/Sources/StreamProtocol/HostSettings.swift" "$T/"
sed '/^import StreamProtocol$/d' "$ROOT/Sources/SillHost/LinkJudge.swift" > "$T/LinkJudge.swift"
cp "${3:-$ROOT/Sources/SillHost/AutoFrameRate.swift}" "$T/AutoFrameRate.swift"
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
