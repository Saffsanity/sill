#!/bin/bash
# Brings the String Catalogs up to date with the source: every string the two apps show (SwiftUI literals,
# String(localized:)) added as a key, the keys no longer in the source listed and marked stale, every translation kept.
# Run it after changing or adding words a person reads, commit the catalogs with the change, and
# Tests/checks/localization passes. It builds nothing: the compiler reads each module once, at low priority, on one
# core (about four minutes in all), and nothing is left behind.
#
#   Scripts/sync-strings.sh                 both catalogs
#   Scripts/sync-strings.sh --drop-stale    and the keys no longer in the source go, with their translations
#
# Packaging/Localizable.xcstrings is Sill for Mac's (SillMenuBar, SillHostCore, StreamProtocol), which make-app.sh
# compiles into Sill.app; iOSClient/Localizable.xcstrings the device's, which Xcode compiles.
#
# StreamProtocol's words show on the device too (the Virtual Desktop's rows, the Desktop button, the settings' names), but
# it is a package the iOS app links, whose strings Xcode doesn't extract into the app's catalog. Its keys go into the iOS
# catalog as manual entries, which Xcode never marks stale, each with the Mac catalog's translations where the iOS one has
# none. (Xcode would make a Swift symbol of each manual entry, and two of these differ only in case, the device's "Open
# Apps on the Virtual Desktop" and the Mac's "Open apps…": the iOS project's STRING_CATALOG_GENERATE_SYMBOLS is NO.
# Nothing used the symbols; every string is String(localized:).)
set -euo pipefail
cd "$(dirname "$0")/.."
drop=0; [ "${1:-}" = --drop-stale ] && drop=1

dev="${DEVELOPER_DIR:-$(xcode-select -p)}"
[ -d "$dev/Platforms/iPhoneSimulator.platform" ] || dev=/Applications/Xcode.app/Contents/Developer
[ -d "$dev/Platforms/iPhoneSimulator.platform" ] || { echo "sync-strings.sh needs Xcode: the Command Line Tools have no iOS SDK." >&2; exit 1; }
export DEVELOPER_DIR="$dev"
out="$(mktemp -d)"; trap 'rm -rf "$out"' EXIT
plugins="$dev/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins"

# read MODULE mac|ios FLAGS FILES… : MODULE's .swiftmodule, which the next ones import, and the strings the compiler finds.
# Each module's strings have a folder of their own: StreamProtocol and SillMenuBar both have a HostSettings.swift.
read_module() {
    local module="$1" side="$2" flags="$3" sdk target platform; shift 3
    if [ "$side" = mac ]; then sdk=macosx platform=MacOSX target=arm64-apple-macos14.0
    else sdk=iphonesimulator platform=iPhoneOS target=arm64-apple-ios17.0-simulator; fi
    mkdir -p "$out/$side/strings-$module"
    # shellcheck disable=SC2086 # the flags are words
    nice -n 19 xcrun swiftc -frontend -emit-module -o "$out/$side/$module.swiftmodule" -module-name "$module" $flags \
        -target "$target" -sdk "$(xcrun --sdk "$sdk" --show-sdk-path)" -swift-version 5 -package-name sill \
        -module-cache-path "$out/$side/cache" -I "$out/$side" -suppress-warnings \
        -plugin-path "$plugins" -plugin-path "$dev/Platforms/$platform.platform/Developer/usr/lib/swift/host/plugins" \
        -emit-localized-strings -emit-localized-strings-path "$out/$side/strings-$module" "$@"
}
for side in mac ios; do
    read_module StreamProtocol $side -parse-as-library Sources/StreamProtocol/*.swift
    read_module SillAudio $side -parse-as-library Sources/SillAudio/*.swift
done
read_module CameraFeed mac -parse-as-library Sources/CameraFeed/*.swift
read_module SillHostCore mac -parse-as-library Sources/SillHost/*.swift
read_module SillMenuBar mac "" Sources/SillMenuBar/*.swift
# The three files of Sill for Mac the iOS project compiles too.
read_module Sill ios "-parse-as-library -D DEBUG" iOSClient/*.swift Sources/SillMenuBar/Thanks.swift Sources/SillMenuBar/{ColorSegments,ConnectionCard}.swift

xcrun xcstringstool sync Packaging/Localizable.xcstrings \
    --stringsdata "$out"/mac/strings-{StreamProtocol,SillHostCore,SillMenuBar}/*.stringsdata
# StreamProtocol's keys on their own, to be manual entries (above). A catalog takes only the keys of the table its file is
# named for, hence the name.
mkdir -p "$out/shared"
echo '{"sourceLanguage":"en","strings":{},"version":"1.0"}' > "$out/shared/Localizable.xcstrings"
xcrun xcstringstool sync "$out/shared/Localizable.xcstrings" --stringsdata "$out"/ios/strings-StreamProtocol/*.stringsdata
xcrun xcstringstool sync iOSClient/Localizable.xcstrings --stringsdata "$out"/ios/strings-Sill/*.stringsdata
python3 - "$drop" "$out/shared/Localizable.xcstrings" Packaging/Localizable.xcstrings iOSClient/Localizable.xcstrings <<'PY'
import json, sys
drop = sys.argv[1] == "1"
shared, mac, ios = (json.load(open(p, encoding="utf-8")) for p in sys.argv[2:])
for key in shared["strings"]:
    entry = ios["strings"].setdefault(key, {})
    entry["extractionState"] = "manual"
    if "comment" in shared["strings"][key]: entry["comment"] = shared["strings"][key]["comment"]
    for language, unit in mac["strings"].get(key, {}).get("localizations", {}).items():
        if language == "en": entry.setdefault("localizations", {})[language] = unit      # a keyed word's English, as the source has it
        entry.setdefault("localizations", {}).setdefault(language, unit)
for path, catalog in ((sys.argv[3], mac), (sys.argv[4], ios)):
    strings = catalog["strings"]
    # A manual entry StreamProtocol no longer has is as stale as one Xcode marks.
    stale = [k for k, e in strings.items() if e.get("extractionState") == "stale"
             or (catalog is ios and e.get("extractionState") == "manual" and k not in shared["strings"])]
    for key in stale:
        print(f"{path}: {'dropped' if drop else 'stale'}: {key!r}")
        if drop: del strings[key]
        else: strings[key]["extractionState"] = "stale"
    text = json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : "))
    open(path, "w", encoding="utf-8").write(text + "\n")
    print(f"{path}: {len(strings)} keys, {len(stale)} {'dropped' if drop else 'stale'}")
PY
