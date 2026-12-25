#!/bin/bash
# usage: Scripts/trackpad-mockup/build.sh OUT.html
# Draws the mockup of the touch controller's trackpad (iOSClient/TouchPadTrackpad.swift) as one HTML page, from the app's own
# numbers: every control where TouchPadRoom.standing and TouchPadLayout put it on each device, and the pad's own outline over
# them. Compiles them with StreamProtocol's sources as one module, as Tests/checks/gamepad does. Shows and runs nothing else.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"; WT="$(cd "$HERE/../.." && pwd)"; OUT="$1"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
[ -n "$OUT" ] || { echo "usage: $0 OUT.html" >&2; exit 2; }
mkdir "$T/src"
cp "$WT"/Sources/StreamProtocol/*.swift "$T/src/"
for f in GamepadPolicy TouchPadLayout TouchPadRoom TouchPadTrackpad PhonePortraitLayout DuoPosture DuoPane FullScreenPolicy; do
    sed '/^import StreamProtocol$/d' "$WT/iOSClient/$f.swift" > "$T/src/$f.swift"
done
cp "$HERE/main.swift" "$T/src/main.swift"
swiftc -O -package-name sill "$T"/src/*.swift -o "$T/draw"
"$T/draw" "$OUT"
