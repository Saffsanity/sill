#!/bin/bash
# usage: build.sh WT OUT [RemovableVolumesPermission.swift override]
# Compiles Removable Volumes' words (Sources/SillMenuBar/RemovableVolumesPermission.swift, the Swift
# standard library only) with this check's main.swift. No AppKit, no TCC, no window.
WT=$1; OUT=$2; T=$(mktemp -d)
cp "${3:-$WT/Sources/SillMenuBar/RemovableVolumesPermission.swift}" "$T/RemovableVolumesPermission.swift"
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
