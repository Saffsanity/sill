#!/bin/bash
# P1 (docs/camera-plan.md §13.4): Sill.app with Sill Camera inside, as Scripts/make-app.sh builds it with
# SILL_CAMERA_EXTENSION=1, signed ad hoc into a folder of its own (SILL_APP_OUT), and checked: the extension's place and
# name; its Info.plist (its identifier under the app's, SYSX, its executable, Core Media I/O's Mach service name, the
# usage words, the app's version, build and macOS floor); the Mach service name inside the extension's app group; its
# entitlements (the App Sandbox and that group, nothing else: no temporary exception since 2026-12-21) and the app's (no
# system-extension.install in a build that is not Developer ID, so it can't activate it); both signatures, strictly, the
# app's deep; the app's seal covering the extension (a changed byte in a copy of it fails the app's check); the
# hardened runtime on both; the same slices in both (arm64 and x86_64 with --universal); the app's camera words
# (NSCameraUsageDescription, docs/camera-plan.md §17 V2) and no camera entitlement in an ad hoc build. Then (step 8)
# the same make-app.sh without SILL_CAMERA_EXTENSION:
# what every release and nightly was until 2026-12-24 and a test build may still be, nothing of Sill Camera in it (no SystemExtensions, no camera
# words, no camera or install entitlement), signed strictly. It never copies anything to /Applications, never activates
# or runs what it built, and installs nothing (CI runs it on every pull request, --universal): each bundle is removed after its checks (--keep keeps them in OUT).
#   Scripts/camera-check/package.sh [--universal] [--keep] [OUT]   (OUT: .build/camera-check by default)
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
universal=0; keep=0; out=""
for a in "$@"; do
    case "$a" in
        --universal) universal=1 ;;
        --keep) keep=1 ;;
        -*) echo "usage: $0 [--universal] [--keep] [OUT]" >&2; exit 2 ;;
        *) out="$a" ;;
    esac
done
out="${out:-$root/.build/camera-check}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
case "$out" in
    /Applications|/Applications/*|"$HOME/Applications"|"$HOME/Applications/"*) echo "refused: $out is an Applications folder" >&2; exit 2 ;;
esac
app="$out/Sill.app"
cam_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Packaging/CameraExtension-Info.plist)"
ext="$app/Contents/Library/SystemExtensions/$cam_id.systemextension"
installed_before="$(stat -f %m /Applications/Sill.app 2>/dev/null || echo none)"
passed=0; failed=0
judge() { if [ "$1" = 0 ]; then passed=$((passed + 1)); echo "ok   $2"; else failed=$((failed + 1)); echo "FAIL $2"; fi; }
is() { [ "$1" = "$2" ]; echo $?; }
plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null || true; }

rm -rf "$app" "$app.partial" "$out/tamper"
echo "building $app (ad hoc, $([ "$universal" = 1 ] && echo "arm64 and x86_64" || echo "this Mac's architecture")); the log is $out/make-app.log"
both=""
if [ "$universal" = 1 ]; then both=1; fi
env SILL_CAMERA_EXTENSION=1 SILL_SIGN_IDENTITY=- SILL_APP_OUT="$app" SILL_UNIVERSAL="$both" \
    Scripts/make-app.sh > "$out/make-app.log" 2>&1 || { tail -30 "$out/make-app.log"; echo "FAIL make-app.sh"; exit 1; }
grep -E '^Built |Sill Camera:' "$out/make-app.log" || true

# The place and the name.
judge "$( [ -d "$ext" ]; echo $?)" "Sill Camera at Contents/Library/SystemExtensions/$cam_id.systemextension"
judge "$(is "$(ls "$app/Contents/Library/SystemExtensions" | xargs)" "$cam_id.systemextension")" "the only thing in SystemExtensions"
app_id="$(plist "$app/Contents/Info.plist" CFBundleIdentifier)"
info="$ext/Contents/Info.plist"
judge "$(is "$(plist "$info" CFBundleIdentifier)" "$app_id.camera")" "its identifier, $cam_id, under the app's ($app_id)"
judge "$(is "$(plist "$info" CFBundlePackageType)" SYSX)" "a system extension's package type (SYSX)"
exe="$ext/Contents/MacOS/$(plist "$info" CFBundleExecutable)"
judge "$( [ -f "$exe" ] && [ -x "$exe" ]; echo $?)" "its executable, $(basename "$exe")"
mach="$(plist "$info" CMIOExtension:CMIOExtensionMachServiceName)"
judge "$(is "$mach" "9B2KKVM937.$cam_id")" "Core Media I/O's Mach service name: $mach"
judge "$( [ -n "$(plist "$info" NSSystemExtensionUsageDescription)" ]; echo $?)" "the usage words macOS shows (NSSystemExtensionUsageDescription)"
spoken="$(cd "$ext/Contents/Resources" 2>/dev/null && for f in *.lproj/InfoPlist.strings; do [ -n "$(plutil -extract NSSystemExtensionUsageDescription raw -o - "$f" 2>/dev/null)" ] && echo "${f%.lproj/*}"; done | sort | xargs)"
app_speaks="$(plutil -convert json -o - "$app/Contents/Info.plist" | python3 -c 'import json,sys; print("\n".join(json.load(sys.stdin).get("CFBundleLocalizations", [])))' | sort | xargs)"
judge "$(is "$spoken" "$app_speaks")" "and in each of the app's languages ($spoken)"
for key in CFBundleShortVersionString CFBundleVersion LSMinimumSystemVersion; do
    judge "$(is "$(plist "$info" "$key")" "$(plist "$app/Contents/Info.plist" "$key")")" "the app's $key ($(plist "$info" "$key"))"
done
# Its stamp (docs/camera-plan.md §25): its sources' alone, so an update of Sill that leaves them as they are keeps the
# Sill Camera that is installed.
stamp="$(plist "$info" SillCameraStamp)"
judge "$( [[ "$stamp" =~ ^[0-9a-f]{64}$ ]]; echo $?)" "its stamp, a SHA-256 ($stamp)"
judge "$(is "$stamp" "$(Scripts/camera-stamp.sh $(lipo -archs "$exe"))")" "the stamp its sources give (Scripts/camera-stamp.sh)"

# Entitlements, read from the signatures.
codesign -d --entitlements - --xml "$ext" > "$out/ext-entitlements.plist" 2>/dev/null || true
codesign -d --entitlements - --xml "$app" > "$out/app-entitlements.plist" 2>/dev/null || true
ents="$out/ext-entitlements.plist"
judge "$(is "$(plist "$ents" com.apple.security.app-sandbox)" true)" "Sill Camera is sandboxed (com.apple.security.app-sandbox)"
group="$(plist "$ents" com.apple.security.application-groups:0)"
judge "$(is "$group" "9B2KKVM937.$cam_id")" "its app group: $group"
judge "$(is "$(plist "$ents" com.apple.security.application-groups:1)" "")" "one app group"
judge "$( [ -n "$group" ] && [ "${mach#"$group"}" != "$mach" ]; echo $?)" "the Mach service name begins with that app group"
# No exception to the sandbox (2026-12-21): macOS 27.3's camera-extension profile does not compile with the read-only
# path exception Sill Camera carried from 2026-11-29 (CameraFeedPass.swift), so Sill Camera never started. It reads
# CameraFeedPolicy.readableFolder with a pass from Sill for Mac instead, of the class every app sandbox honours.
readable="$(sed -n 's/.*package static let readableFolder = "\(.*\)".*/\1/p' Sources/CameraFeed/CameraFeedPolicy.swift)"
judge "$(is "$readable" "/Applications/")" "the one folder Sill's pass opens to Sill Camera: $readable"
judge "$(is "$(sed -n 's/.*package static let passClass = "\(.*\)".*/\1/p' Sources/CameraFeed/CameraFeedPolicy.swift)" "com.apple.app-sandbox.read")" "the pass is a read pass (com.apple.app-sandbox.read)"
judge "$( ! grep -q 'temporary-exception' "$ents"; echo $?)" "no temporary exception in its entitlements (macOS 27.3 starts no camera extension that has the path one)"
keys="$(plutil -convert json -o - "$ents" 2>/dev/null | python3 -c 'import json,sys; print(" ".join(sorted(json.load(sys.stdin))))' 2>/dev/null || true)"
judge "$(is "$keys" "com.apple.security.app-sandbox com.apple.security.application-groups")" "nothing else in its entitlements ($keys)"
judge "$( ! grep -q 'system-extension.install' "$out/app-entitlements.plist"; echo $?)" "an ad hoc Sill.app does not ask for system-extension.install, so it can't activate Sill Camera"
judge "$( ! grep -q 'security.device.camera' "$out/app-entitlements.plist"; echo $?)" "nor for the camera entitlement (only a build that can install Sill Camera does)"
judge "$( [ -n "$(plist "$app/Contents/Info.plist" NSCameraUsageDescription)" ]; echo $?)" "the app's camera words, should feeding Sill Camera count as using a camera (NSCameraUsageDescription)"

# The signatures.
judge "$(codesign --verify --strict "$ext" >/dev/null 2>&1; echo $?)" "Sill Camera's signature, strictly"
judge "$(codesign --verify --strict --deep "$app" >/dev/null 2>&1; echo $?)" "the app's signature, strictly and deep"
for code in "$app" "$ext"; do
    details="$(codesign -dvvv "$code" 2>&1 || true)"
    judge "$(grep -q '^CodeDirectory .*flags=.*runtime' <<<"$details"; echo $?)" "$(basename "$code"): the hardened runtime"
    judge "$(grep -q '^Signature=adhoc' <<<"$details"; echo $?)" "$(basename "$code"): signed ad hoc"
done
mkdir -p "$out/tamper"
ditto "$app" "$out/tamper/Sill.app"
printf '\n' >> "$out/tamper/Sill.app/Contents/Library/SystemExtensions/$cam_id.systemextension/Contents/Info.plist"
judge "$( ! codesign --verify --strict --deep "$out/tamper/Sill.app" >/dev/null 2>&1; echo $?)" "a changed byte in Sill Camera breaks the app's signature (the app seals it)"
rm -rf "$out/tamper"

# The slices.
app_archs="$(lipo -archs "$app/Contents/MacOS/$(plist "$app/Contents/Info.plist" CFBundleExecutable)" | tr ' ' '\n' | sort | xargs)"
ext_archs="$(lipo -archs "$exe" | tr ' ' '\n' | sort | xargs)"
judge "$(is "$ext_archs" "$app_archs")" "the app's slices in Sill Camera ($ext_archs)"
if [ "$universal" = 1 ]; then
    judge "$(is "$ext_archs" "arm64 x86_64")" "both architectures (SILL_UNIVERSAL=1)"
fi

if [ "$keep" = 1 ]; then echo "kept: $app"; else rm -rf "$app"; echo "removed $app"; fi

# Without SILL_CAMERA_EXTENSION: a Sill.app with nothing of Sill Camera in it (release.sh ships none such).
plain="$out/plain/Sill.app"
rm -rf "$out/plain"; mkdir -p "$out/plain"
env -u SILL_CAMERA_EXTENSION SILL_SIGN_IDENTITY=- SILL_APP_OUT="$plain" SILL_UNIVERSAL="$both" \
    Scripts/make-app.sh > "$out/make-app-plain.log" 2>&1 || { tail -30 "$out/make-app-plain.log"; echo "FAIL make-app.sh without the extension"; exit 1; }
grep -E '^Built ' "$out/make-app-plain.log" || true
judge "$( [ ! -e "$plain/Contents/Library/SystemExtensions" ]; echo $?)" "without it: no Contents/Library/SystemExtensions"
judge "$( [ -z "$(plist "$plain/Contents/Info.plist" NSCameraUsageDescription)" ]; echo $?)" "without it: no camera words"
codesign -d --entitlements - --xml "$plain" > "$out/plain-entitlements.plist" 2>/dev/null || true
judge "$( ! grep -qE 'security.device.camera|system-extension.install' "$out/plain-entitlements.plist"; echo $?)" "without it: neither entitlement"
files="$(cd "$plain" && find . -type f -not -path './Contents/_CodeSignature/*' -not -path './Contents/Library/Audio/*' | sort | xargs)"
# The languages' files are those Xcode's compiler names for the two String Catalogs make-app.sh compiles, so a language added
# to the catalogs needs no change here; the languages the app says it has are then the folders it holds.
words="$(for catalog in Localizable InfoPlist; do
    xcrun xcstringstool compile "Packaging/$catalog.xcstrings" --dry-run --output-directory "$plain/Contents/Resources"
done | sed -E 's|^.*/([^/]+\.lproj/[^/]+)$|./Contents/Resources/\1|')"
wanted="$(printf '%s\n' ./Contents/Info.plist ./Contents/MacOS/Sill ./Contents/PkgInfo ./Contents/Resources/AppIcon.icns ./Contents/Resources/Assets.car "$words" | sort | xargs)"
judge "$(is "$files" "$wanted")" "without it: the bundle's files as ever and the catalogs' languages, beside Sill Microphone's ($files)"
if [ "$files" != "$wanted" ]; then echo "     expected: $wanted"; fi
held="$(cd "$plain/Contents/Resources" && find . -name '*.lproj' | sed -E 's|^\./(.*)\.lproj$|\1|' | sort | xargs)"
says="$(plutil -convert json -o - "$plain/Contents/Info.plist" | python3 -c 'import json,sys; print("\n".join(json.load(sys.stdin).get("CFBundleLocalizations", [])))' | sort | xargs)"
judge "$(is "$held" "$says")" "without it: a folder for each language the app says it has ($says)"
judge "$(codesign --verify --strict --deep "$plain" >/dev/null 2>&1; echo $?)" "without it: the signature, strictly and deep"
if [ "$keep" = 1 ]; then echo "kept: $plain"; else rm -rf "$out/plain"; echo "removed $plain"; fi

# Nothing installed.
judge "$(is "$(stat -f %m /Applications/Sill.app 2>/dev/null || echo none)" "$installed_before")" "/Applications/Sill.app untouched"
echo "P1: $passed of $((passed + failed)) ok"
[ "$failed" = 0 ]
