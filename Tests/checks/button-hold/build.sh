#!/bin/bash
# usage: build.sh WT OUT [OVERRIDE]
# Compiles the check with StreamProtocol's sources as one module, -package-name sill for the host file's
# `package` access: Sources/SillHost/ButtonHold.swift with its `import StreamProtocol` stripped, or OVERRIDE
# in its place (the mutants').
WT=$1; OUT=$2; SRC=${3:-$WT/Sources/SillHost/ButtonHold.swift}; T=$(mktemp -d)
cp "$WT"/Sources/StreamProtocol/*.swift "$T"/
sed '/^import StreamProtocol$/d' "$SRC" > "$T/ButtonHold.swift"
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
