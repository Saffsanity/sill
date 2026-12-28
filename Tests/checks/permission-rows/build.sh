#!/bin/bash
# usage: build.sh WT OUT [REMOVABLE_OVERRIDE] [ControllerPermission.swift=OVERRIDE]
# Compiles Removable Volumes' words (Sources/SillMenuBar/RemovableVolumesPermission.swift) and Game Controllers'
# (ControllerPermission.swift, docs/game-controller-plan.md), Foundation only, with this check's main.swift, and
# native touch's row (NativeTouchPermission.swift; NativeTouchPermission.swift=PATH replaces it). No
# AppKit, no TCC, no window. A bare path replaces RemovableVolumesPermission.swift; ControllerPermission.swift=PATH
# replaces that one (the mutants').
WT=$1; OUT=$2; shift 2; T=$(mktemp -d)
NT="$WT/Sources/SillMenuBar/NativeTouchPermission.swift"
RV="$WT/Sources/SillMenuBar/RemovableVolumesPermission.swift"; CP="$WT/Sources/SillMenuBar/ControllerPermission.swift"
for o in "$@"; do case "$o" in ControllerPermission.swift=*) CP="${o#*=}" ;; NativeTouchPermission.swift=*) NT="${o#*=}" ;; *) RV="$o" ;; esac; done
cp "$RV" "$T/RemovableVolumesPermission.swift"
cp "$CP" "$T/ControllerPermission.swift"
cp "$NT" "$T/NativeTouchPermission.swift"
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
