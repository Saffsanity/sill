#!/bin/bash
# usage: build.sh WT OUT [FILE=OVERRIDE ...]
# Compiles the check with StreamProtocol's sources as one module: iOSClient/GamepadPolicy.swift,
# iOSClient/TouchPadLayout.swift, iOSClient/TouchPadRoom.swift, iOSClient/TouchPadTrackpad.swift and, read only, what places the controller (the phone's rows,
# PhonePortraitLayout.swift; the Duo's poses and columns, DuoPosture.swift, and its pad's travel, DuoPane.swift; the edge band, FullScreenPolicy.swift), each with its
# `import StreamProtocol` stripped. FILE=OVERRIDE (a basename, then a path) compiles OVERRIDE in FILE's place (the mutants').
WT=$1; OUT=$2; shift 2; T=$(mktemp -d)
FILES=(iOSClient/GamepadPolicy.swift iOSClient/TouchPadLayout.swift iOSClient/TouchPadRoom.swift iOSClient/TouchPadTrackpad.swift
       iOSClient/PhonePortraitLayout.swift iOSClient/DuoPosture.swift iOSClient/DuoPane.swift iOSClient/FullScreenPolicy.swift)
cp "$WT"/Sources/StreamProtocol/*.swift "$T"/
for rel in "${FILES[@]}"; do
    f="$(basename "$rel")"; src="$WT/$rel"
    for o in "$@"; do [ "${o%%=*}" = "$f" ] && src="${o#*=}"; done
    sed '/^import StreamProtocol$/d' "$src" > "$T/$f"
done
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O -wmo -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
