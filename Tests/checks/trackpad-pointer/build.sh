#!/bin/bash
# usage: build.sh WT OUT [TrackpadPointer.swift override]
# Compiles TrackpadPointer.swift with StreamProtocol's sources as one module: a copy beside OUT, its
# `import StreamProtocol` stripped.
set -euo pipefail
WT=$1; OUT=$2
sed '/^import StreamProtocol$/d' "${3:-$WT/Sources/SillHost/TrackpadPointer.swift}" > "$OUT-TrackpadPointer.swift"
swiftc -O "$WT/Sources/StreamProtocol"/*.swift "$OUT-TrackpadPointer.swift" "$(dirname "$0")/main.swift" -o "$OUT"
