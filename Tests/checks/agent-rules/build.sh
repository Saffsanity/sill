#!/bin/bash
# usage: build.sh WT OUT [FOLDER with changed copies of the sources]
# Compiles the AI agents' pure rules (Foundation only) with this check's main.swift. No socket, no app.
WT=$1; OUT=$2; T=$(mktemp -d)
for f in AgentTools MCPFront AgentPolicy AgentWire; do
    if [ -n "${3:-}" ] && [ -f "$3/$f.swift" ]; then cp "$3/$f.swift" "$T/"; else cp "$WT/Sources/SillMenuBar/$f.swift" "$T/"; fi
done
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -Onone "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
