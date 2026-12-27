#!/bin/bash
# usage: build.sh WT OUT [FILE=OVERRIDE ...]
# Compiles the check with StreamProtocol's sources as one module, -package-name sill for the host files' `package` access,
# each with its `import StreamProtocol` stripped. FILE=OVERRIDE (a basename, then a path) compiles OVERRIDE in FILE's place
# (the mutants'). CHECK_OPT=-Onone compiles in half the time.
WT=$1; OUT=$2; shift 2; T=$(mktemp -d)
FILES=(Sources/SillHost/LostInput.swift Sources/SillHost/NativeTouchPolicy.swift Sources/SillHost/NativeTouchTitleBar.swift Sources/SillHost/TouchscreenReports.swift Sources/SillHost/CaptureScale.swift
       Sources/SillHost/LockPolicy.swift iOSClient/PointerPresence.swift iOSClient/NativeTouchStroke.swift iOSClient/TouchHold.swift)
for f in "$WT"/Sources/StreamProtocol/*.swift; do FILES+=("${f#"$WT"/}"); done
for rel in "${FILES[@]}"; do
    f="$(basename "$rel")"; src="$WT/$rel"
    for o in "$@"; do [ "${o%%=*}" = "$f" ] && src="${o#*=}"; done
    sed '/^import StreamProtocol$/d' "$src" > "$T/$f"
done
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc "${CHECK_OPT:--O}" -wmo -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
