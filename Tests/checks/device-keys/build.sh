#!/bin/bash
# usage: build.sh TREE OUT
# Compiles, from TREE, the rule (Sources/SillHost/DeviceKeys.swift), Sill.app's guard and its main menu
# (Sources/SillMenuBar/DeviceKeyGuard.swift, MainMenu.swift) and StreamProtocol as one module with this check's
# main.swift, which stands in for Stats and AppDelegate. DarkenPolicy's tag is the real one: its line, copied out.
WT=$1; OUT=$2; T=$(mktemp -d)
cp "$WT"/Sources/StreamProtocol/*.swift "$T"/
for f in SillHost/DeviceKeys.swift SillMenuBar/DeviceKeyGuard.swift SillMenuBar/MainMenu.swift; do
    grep -v -E '^import (StreamProtocol|SillHostCore)$' "$WT/Sources/$f" > "$T/$(basename "$f")"
done
{ echo "enum DarkenPolicy {"; grep -E '^ *package static let eventTag' "$WT/Sources/SillHost/DarkenPolicy.swift"; echo "}"; } > "$T/Tag.swift"
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -Onone -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error"; rm -rf "$T"
