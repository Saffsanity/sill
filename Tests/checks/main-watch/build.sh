#!/bin/bash
# usage: build.sh WT OUT [MainWatchPolicy.swift override] [MainWatch.swift override] [ReopenPolicy.swift override]
# Compiles Sources/SillHost/MainWatchPolicy.swift, MainWatch.swift and ReopenPolicy.swift as one module with this check's main.swift, which
# reads the wiring as text in the repository it is given.
WT=$1; OUT=$2; T=$(mktemp -d)
cp "${3:-$WT/Sources/SillHost/MainWatchPolicy.swift}" "$T/MainWatchPolicy.swift"
cp "${4:-$WT/Sources/SillHost/MainWatch.swift}" "$T/MainWatch.swift"
cp "${5:-$WT/Sources/SillHost/ReopenPolicy.swift}" "$T/ReopenPolicy.swift"
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error|warning"
rm -rf "$T"
