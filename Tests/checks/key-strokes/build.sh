#!/bin/bash
# usage: build.sh WT OUT [FILE=OVERRIDE ...]
# Compiles the check with StreamProtocol's sources as one module, -package-name sill for the host
# file's `package` access: Sources/SillHost/KeyStrokes.swift (the Mac's side), iOSClient/KeyChords.swift
# (the device's) and iOSClient/TextComposition.swift (its KeyTyping: who types a hardware keyboard's
# characters), each with its `import StreamProtocol` stripped.
# FILE=OVERRIDE (a basename, then a path) compiles OVERRIDE in FILE's place (the mutants', and a
# rule from before, to show what the check finds in it): one of those three, or one of StreamProtocol's
# files (ISOKeys.swift, the ISO keyboards' two extra keys; LanguageKeys.swift, Kana and Eisu).
WT=$1; OUT=$2; shift 2; T=$(mktemp -d)
FILES=(Sources/SillHost/KeyStrokes.swift iOSClient/KeyChords.swift iOSClient/TextComposition.swift)
cp "$WT"/Sources/StreamProtocol/*.swift "$T"/
for o in "$@"; do f="${o%%=*}"; [ -f "$WT/Sources/StreamProtocol/$f" ] && cp "${o#*=}" "$T/$f"; done
for rel in "${FILES[@]}"; do
    f="$(basename "$rel")"; src="$WT/$rel"
    for o in "$@"; do [ "${o%%=*}" = "$f" ] && src="${o#*=}"; done
    sed '/^import StreamProtocol$/d' "$src" > "$T/$f"
done
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O -wmo -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
