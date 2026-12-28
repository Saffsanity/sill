#!/bin/bash
# usage: build.sh WT OUT [FILE=OVERRIDE ...]
# Compiles the check with StreamProtocol's sources as one module, -package-name sill for the host
# file's `package` access: Sources/SillHost/PenTablet.swift, PenEvents.swift and CursorClass.swift (the Mac's side)
# and iOSClient/PenStrokes.swift (the device's), each with its `import StreamProtocol` stripped.
# FILE=OVERRIDE (a basename, then a path) compiles OVERRIDE in FILE's place (the mutants').
WT=$1; OUT=$2; shift 2; T=$(mktemp -d)
FILES=(Sources/SillHost/PenTablet.swift Sources/SillHost/PenEvents.swift Sources/SillHost/CursorClass.swift iOSClient/PenStrokes.swift)
cp "$WT"/Sources/StreamProtocol/*.swift "$T"/
for rel in "${FILES[@]}"; do
    f="$(basename "$rel")"; src="$WT/$rel"
    for o in "$@"; do [ "${o%%=*}" = "$f" ] && src="${o#*=}"; done
    sed '/^import StreamProtocol$/d' "$src" > "$T/$f"
done
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O -wmo -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
