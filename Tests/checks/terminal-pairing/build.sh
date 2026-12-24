#!/bin/bash
# usage: build.sh WT OUT [TerminalPairing.swift override]
# Compiles the pure rules of pairing from the terminal (Sources/SillMenuBar/TerminalPairing.swift, Foundation only)
# with this check's main.swift. No socket, no password, no app.
WT=$1; OUT=$2; T=$(mktemp -d)
cp "${3:-$WT/Sources/SillMenuBar/TerminalPairing.swift}" "$T/TerminalPairing.swift"
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
