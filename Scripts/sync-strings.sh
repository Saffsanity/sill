#!/bin/bash
# Brings Packaging/Localizable.xcstrings, the String Catalog Sill for Mac's translations live in, up
# to date with the source: every string the Mac's code shows (SwiftUI literals, String(localized:))
# added as a key, a string no longer in the source marked stale, every translation kept. Run it after
# changing or adding words the Mac shows, then translate the new keys (Xcode opens the catalog, or
# edit its JSON); make-app.sh compiles it into Sill.app.
#
#   Scripts/sync-strings.sh
#
# Each module's strings are exported on their own: StreamProtocol and SillMenuBar both have a
# HostSettings.swift, and the compiler names each .stringsdata after its source file, so one shared
# folder would keep only one of them. The build has a folder of its own, made afresh each run, since
# an incremental build that compiles nothing writes no strings. The iOS app's catalogs
# (iOSClient/Localizable.xcstrings, InfoPlist.xcstrings) are Xcode's: it extracts them as it builds,
# all but StreamProtocol's keys, which this adds to it (below).
set -euo pipefail
cd "$(dirname "$0")/.."

out="$PWD/.build/strings"   # absolute: the compiler runs elsewhere
rm -rf "$out"
for target in StreamProtocol SillHostCore SillMenuBar; do
    mkdir -p "$out/strings-$target"
    swift build -c release --scratch-path "$out/build" --target "$target" \
        -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$out/strings-$target"
done
xcrun xcstringstool sync Packaging/Localizable.xcstrings --stringsdata "$out"/strings-*/*.stringsdata

# StreamProtocol's words show on the device too (the Virtual Desktop's rows, the Desktop button, the
# settings' names), but it is a package the iOS app links, whose strings Xcode doesn't extract into
# the app's catalog. Its keys go into iOSClient/Localizable.xcstrings as manual entries, which Xcode
# never marks stale, each with the Mac catalog's translations where the iOS one has none.
# (Xcode would make a Swift symbol of each manual entry, and two of these differ only in case, the
# device's "Open Apps on the Virtual Desktop" and the Mac's "Open apps…": the iOS project's
# STRING_CATALOG_GENERATE_SYMBOLS is NO. Nothing used the symbols; every string is String(localized:).)
# (Named Localizable.xcstrings: a catalog takes only the keys of the table its file is named for.)
mkdir -p "$out/shared"
echo '{"sourceLanguage":"en","strings":{},"version":"1.0"}' > "$out/shared/Localizable.xcstrings"
xcrun xcstringstool sync "$out/shared/Localizable.xcstrings" --stringsdata "$out"/strings-StreamProtocol/*.stringsdata
python3 - "$out/shared/Localizable.xcstrings" Packaging/Localizable.xcstrings iOSClient/Localizable.xcstrings <<'PY'
import json, sys
shared, mac, ios = (json.load(open(p, encoding="utf-8")) for p in sys.argv[1:])
added = 0
for key in shared["strings"]:
    entry = ios["strings"].setdefault(key, {})
    added += not entry
    entry["extractionState"] = "manual"
    for language, unit in mac["strings"].get(key, {}).get("localizations", {}).items():
        entry.setdefault("localizations", {}).setdefault(language, unit)
text = json.dumps(ios, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : "))
open(sys.argv[3], "w", encoding="utf-8").write(text + "\n")
print(f"iOSClient/Localizable.xcstrings: {len(shared['strings'])} of StreamProtocol's keys, {added} new")
PY
echo "Packaging/Localizable.xcstrings: $(grep -c '"extractionState" : "stale"' Packaging/Localizable.xcstrings || true) stale"
