#!/bin/bash
# The touch rig (docs/trackpad-gestures-plan.md §9.2, H7): the app's real TrackpadView.swift and
# InputOverlay.swift, with TrackpadGestures.swift, TextComposition.swift and the picture's zoom (StreamZoom.swift, or
# PhonePortraitLayout.swift where #196's first version kept it) where the sources have them, compiled into a scratch
# app for the iOS simulator that drives both surfaces with synthesized touches (TouchSynth, private
# UIKit calls, test only) and logs what each would send the Mac. Nothing reaches the Mac: `send` and
# `sendGesture` only log. Never linked into the app.
#
#   Tests/touchrig/run.sh NAME                 the working tree's surfaces; the log is .build/touchrig/NAME.log
#   Tests/touchrig/run.sh --rev REV NAME       the surfaces as they are at REV (git show), for a baseline
#   Tests/touchrig/run.sh --switch off NAME    sendGesture answers false, as with the device's switch off
#   Tests/touchrig/compare.py BASE.log NEW.log [OFF.log]   H7's verdict
#   RIG_ONLY=zoom Tests/touchrig/run.sh NAME   the overlay's zoom strokes alone (#65), where the sources have the zoom
#   RIG_ONLY=hold Tests/touchrig/run.sh NAME   the overlay's touch and hold alone (#178): Hold, Then Drag on, as on a
#                                              fresh install (#292): a right click at the lift, or a drag once it moves;
#                                              with RIG_HOLD=off (any run) off: a right click at the hold, as before
#   RIG_ONLY=edge Tests/touchrig/run.sh NAME   the strokes at the left edge alone (full screen, docs/full-screen-plan.md):
#                                              the controls shown on both surfaces, then hidden with the swipe in listening
#   RIG_ONLY=reveal Tests/touchrig/run.sh NAME the hidden strokes alone; with RIG_ORIENT=landscape the scene is turned
#                                              on its side first (an iPhone-idiom simulator, the Duo's: iPadOS refuses)
#   Tests/touchrig/compare.py --edge BASE.log NEW.log   their verdict: shown, every stroke as main's; hidden, a swipe in
#                                              from the band brings the controls and sends nothing, anything else goes
#                                              on whole, in order (where the sources have RevealEdgePan.swift)
#   RIG_ONLY=pad Tests/touchrig/run.sh NAME    Trackpad mode (TouchMode, #178): the trackpad laid over the overlay as the
#                                              app lays it over the picture, at the left edge, the swipe in listening and not
#   RIG_ONLY=padzoom Tests/touchrig/run.sh NAME   Zoom from the Trackpad (#508): the on-screen trackpad's pinch on the picture
#   Tests/touchrig/compare.py --padzoom NEW.log   its verdict, within the one log: a pinch zooms and sends nothing, two
#                                              fingers moving together scroll a zoomed picture's Mac and leave the zoom
#   Tests/touchrig/compare.py --pad NEW.log    its verdict, within the one log: a swipe in sends nothing; every other stroke
#                                              held by it sends what the same stroke sends unheld, the pointer's travel
#                                              too; the pad still answers after a stroke the swipe in held; nothing reaches
#                                              the picture under the pad. A log of sources from before the fix (#222's
#                                              head, daa7b5e4, or main) shows what it fixes
#
# It runs on a simulator of its own, named by SILL_TOUCHRIG_SIM (default "Sill touchrig"), made (an
# iPad Pro 11-inch (M5) on the newest iOS) when there is none and deleted afterwards only when this
# run made it. Never the shared iPad Pro 13", never `simctl io recordVideo`, no XCUITest. About 2.5 GB
# while the simulator exists. Limits: synthesized touches, not glass; iPadOS's own gestures and the
# editing overlay are out of its reach.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
rev="" switch=on name=""
while [ $# -gt 0 ]; do
    case "$1" in
        --rev) rev="$2"; shift 2 ;;
        --switch) switch="$2"; shift 2 ;;
        -*) echo "usage: Tests/touchrig/run.sh [--rev REV] [--switch on|off] NAME" >&2; exit 2 ;;
        *) name="$1"; shift ;;
    esac
done
[ -n "$name" ] || { echo "usage: Tests/touchrig/run.sh [--rev REV] [--switch on|off] NAME" >&2; exit 2; }
out="$root/.build/touchrig"
work="$out/$name"
rm -rf "$work"; mkdir -p "$work/src" "$work/TouchRig.app"

# The sources, from the working tree or REV. A file REV does not have is left out. DuoPosture.swift (pure) since the
# laptop pose's keyboard readings (#215) made InputOverlay.swift's KeyboardFrameMonitor use it.
fetch() {
    if [ -z "$rev" ]; then
        [ -f "$root/$1" ] && cp "$root/$1" "$work/src/$(basename "$1")" || true
    else
        git -C "$root" show "$rev:$1" > "$work/src/$(basename "$1")" 2>/dev/null || rm -f "$work/src/$(basename "$1")"
    fi
}
for f in iOSClient/TrackpadView.swift iOSClient/InputOverlay.swift iOSClient/PointerPresence.swift \
         iOSClient/TrackpadGestures.swift iOSClient/KeyChords.swift iOSClient/PortraitStreamScreen.swift \
         iOSClient/HardwareKeyboardPolicy.swift iOSClient/HardwareKeyMap.swift iOSClient/TextComposition.swift iOSClient/StreamZoom.swift \
         iOSClient/PhonePortraitLayout.swift iOSClient/FullScreenPolicy.swift iOSClient/RevealEdgePan.swift \
         iOSClient/DuoPosture.swift iOSClient/TouchHold.swift iOSClient/PinchRouting.swift iOSClient/SoftNewlines.swift \
         iOSClient/DictatedLines.swift iOSClient/RowTyping.swift \
         iOSClient/TextFieldKeyboard.swift iOSClient/PenStrokes.swift \
         iOSClient/NativeTouchStroke.swift iOSClient/TypingPalms.swift iOSClient/UnsentInput.swift iOSClient/DuoPane.swift iOSClient/SystemSuggestions.swift; do
    fetch "$f"
done
# StreamProtocol whole, as REV or the working tree has it: the surfaces and their rules use more of it than
# Input.swift (Reverse Scrolling's ScrollDirection.swift, the clipboard's paste key in KeyChords.swift since #64).
if [ -z "$rev" ]; then sp=$(cd "$root" && ls Sources/StreamProtocol/*.swift); else sp=$(git -C "$root" ls-tree --name-only "$rev" Sources/StreamProtocol/ | grep '\.swift$'); fi
for f in $sp; do fetch "$f"; done
spfiles=$(for f in $sp; do basename "$f"; done)
cd "$work/src"
# One module: StreamProtocol is compiled in, so every import of it goes.
sed -i '' '/^import StreamProtocol$/d' *.swift
# HIDKey, the app's own (RowTyping.swift; before 2026-12-22 cut from PortraitStreamScreen.swift), with KeyModifiers where the sources keep
# it there (before KeyChords.swift, which the surfaces' shortcuts and hardware keys go through).
sed -n '/^\/\/ MARK: - Keys$/,/^\/\/ MARK: - Screen$/p' PortraitStreamScreen.swift > Keys.swift
rm PortraitStreamScreen.swift
flags=()
# The gestures when the surfaces have them (the stroke gate and `sendGesture`), and the picture's zoom (#65).
if grep -q "var sendGesture" TrackpadView.swift; then flags+=(-D GESTURES); fi
if grep -q "StreamZoom" InputOverlay.swift; then flags+=(-D ZOOM); fi
# Hold, Then Drag (#292), where the overlay asks it: the rig then says in its log whether it was on (RIG_HOLD).
if grep -q "holdThenDragOn" InputOverlay.swift; then flags+=(-D HOLD); fi
# Full screen's swipe in from the left edge (docs/full-screen-plan.md), where the sources have it: on the rig's window.
if [ -f RevealEdgePan.swift ]; then flags+=(-D REVEAL); fi
# Zoom from the Trackpad (#508), where the sources have it.
if grep -q "func zoomPicture" TrackpadView.swift; then flags+=(-D PADZOOM); fi
# Trackpad mode's pad over the picture (TouchMode, #178), where the sources have it: the rig lays it over the overlay
# with `overPicture`; before, the plain surface, as #222's first version laid it.
if grep -q "overPicture: Bool" TrackpadView.swift; then flags+=(-D PADOVER); fi
# Keyboard for Text Fields (#310), where the sources have it: its rule whole, its glue a stand-in (Stubs.swift).
if [ -f TextFieldKeyboard.swift ]; then flags+=(-D FIELDS); fi
# Autocorrect and Suggestions, likewise.
if [ -f SystemSuggestions.swift ]; then flags+=(-D SUGGESTIONS); fi
cp "$here/Stubs.swift" "$here/main.swift" "$here/TouchSynth.h" "$here/TouchSynth.m" "$here/Bridging.h" .

target=arm64-apple-ios17.0-simulator
xcrun -sdk iphonesimulator clang -target $target -fobjc-arc -Wall -c TouchSynth.m -o TouchSynth.o
xcrun -sdk iphonesimulator swiftc -target $target -swift-version 5 -module-name TouchRig -Onone ${flags[@]+"${flags[@]}"} \
    -package-name sill -import-objc-header Bridging.h Stubs.swift Keys.swift $spfiles $(ls PointerPresence.swift TrackpadGestures.swift KeyChords.swift HardwareKeyboardPolicy.swift HardwareKeyMap.swift TextComposition.swift SoftNewlines.swift DictatedLines.swift RowTyping.swift StreamZoom.swift PhonePortraitLayout.swift FullScreenPolicy.swift RevealEdgePan.swift DuoPosture.swift TouchHold.swift PinchRouting.swift TextFieldKeyboard.swift PenStrokes.swift TypingPalms.swift UnsentInput.swift DuoPane.swift NativeTouchStroke.swift SystemSuggestions.swift 2>/dev/null) \
    TrackpadView.swift InputOverlay.swift main.swift TouchSynth.o -o "$work/TouchRig.app/TouchRig"
cat > "$work/TouchRig.app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>TouchRig</string>
<key>CFBundleIdentifier</key><string>me.saffer.sill.touchrig</string>
<key>CFBundleName</key><string>TouchRig</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleSupportedPlatforms</key><array><string>iPhoneSimulator</string></array>
<key>MinimumOSVersion</key><string>17.0</string>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
<key>UIApplicationSupportsIndirectInputEvents</key><true/>
<key>UISupportedInterfaceOrientations</key><array><string>UIInterfaceOrientationPortrait</string><string>UIInterfaceOrientationLandscapeLeft</string><string>UIInterfaceOrientationLandscapeRight</string></array>
<key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
<key>UILaunchScreen</key><dict/>
</dict></plist>
PLIST
codesign -s - --force "$work/TouchRig.app" >/dev/null 2>&1

# The simulator.
sim="${SILL_TOUCHRIG_SIM:-Sill touchrig}"
udid="$(xcrun simctl list devices -j | python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for d in devices:
        if d["name"] == name and d.get("isAvailable", True): print(d["udid"]); raise SystemExit
' "$sim")"
made=0
if [ -z "$udid" ]; then
    runtime="$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
ios = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
print(sorted(ios, key=lambda r: [int(x) for x in r["version"].split(".")])[-1]["identifier"])')"
    udid="$(xcrun simctl create "$sim" com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11-inch-M5-12GB "$runtime")"
    made=1
fi
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b >/dev/null
xcrun simctl install "$udid" "$work/TouchRig.app"
log="$out/$name.log"
SIMCTL_CHILD_RIG_SWITCH="$switch" SIMCTL_CHILD_RIG_ONLY="${RIG_ONLY:-}" SIMCTL_CHILD_RIG_ORIENT="${RIG_ORIENT:-}" SIMCTL_CHILD_RIG_HOLD="${RIG_HOLD:-}" perl -e 'alarm shift; exec @ARGV' 600 \
    xcrun simctl launch --console-pty --terminate-running-process "$udid" me.saffer.sill.touchrig > "$log" 2>&1 || true
xcrun simctl uninstall "$udid" me.saffer.sill.touchrig || true
if [ "$made" = 1 ]; then xcrun simctl shutdown "$udid" || true; xcrun simctl delete "$udid" || true; fi
grep -q '^RIG done' "$log" || { echo "touchrig: the run did not finish; see $log" >&2; exit 1; }
echo "touchrig: $(grep -c '^===' "$log") scenarios, the log is $log"
