#!/bin/bash
# Sill Camera's stamp (docs/camera-plan.md §25): one SHA-256 of everything the camera extension is built from, written by
# make-app.sh into its Info.plist as SillCameraStamp. Sill for Mac compares the installed Sill Camera's stamp with its own
# (CameraExtensionPolicy.keeps) and replaces Sill Camera only when they differ, so an update of Sill that does not touch
# it leaves the one that runs alone. The same sources give the same stamp anywhere: no build number, no version, no commit,
# no time and no path of this Mac goes in.
#
#   Scripts/camera-stamp.sh [ARCH…]                 print the stamp (ARCH: the slices built, this Mac's by default)
#   Scripts/camera-stamp.sh --list [ARCH…]          print what goes into it, one line each (what the stamp is the hash of)
#   Scripts/camera-stamp.sh --write PLIST [ARCH…]   put it into PLIST as SillCameraStamp, and read it back
#
# Not in it either: Sill Camera's sentence in the other languages (Packaging/CameraExtension-InfoPlist.xcstrings), for words
# alone replace no camera; they come with the next one that is replaced.
# In it: every file of Sources/SillCameraExtension and Sources/CameraFeed (but the ones below), the extension's
# entitlements and Info.plist template (before a build's versions go in), Package.swift's lines for its targets, the
# lines of make-app.sh that compile, join and sign it, and the slices. Not in it: the version of Xcode or its SDK, so a
# build machine's update does not replace every camera. To replace Sill Camera all the same, raise SillCameraRevision in
# Packaging/CameraExtension-Info.plist, which the stamp covers.
# Checked by Tests/checks/camera-stamp and, in the bundle itself, by make-app.sh and Scripts/camera-check/package.sh.
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."

# Sill for Mac's side of the feed, in CameraFeed because it shares its encodings: nothing of Sill Camera uses these files
# (Tests/checks/camera-stamp holds them to that), so a change to one is no reason to replace it.
app_only="Sources/CameraFeed/CameraSinkPolicy.swift Sources/CameraFeed/CameraFit.swift Sources/CameraFeed/CameraFitPolicy.swift"

for d in Sources/SillCameraExtension Sources/CameraFeed; do
    if [ ! -d "$d" ]; then echo "error: no $d to stamp Sill Camera from" >&2; exit 1; fi
done

what=stamp; plist=""
case "${1:-}" in
    --list) what=list; shift ;;
    --write) what=write; plist="${2:?--write needs the Info.plist}"; shift 2 ;;
    -*) echo "usage: $0 [--list | --write PLIST] [ARCH…]" >&2; exit 2 ;;
esac
if [ "$#" -eq 0 ]; then set -- "$(uname -m)"; fi

inputs() {
    echo "sill-camera-stamp 1"
    echo "slices $(printf '%s\n' "$@" | sort -u | tr '\n' ' ' | sed 's/ $//')"
    local f
    { find Sources/SillCameraExtension Sources/CameraFeed -type f ! -name '.*'
      echo Packaging/CameraExtension-Info.plist
      echo Packaging/SillCameraExtension.entitlements; } | sort | while IFS= read -r f; do
        case " $app_only " in *" $f "*) continue ;; esac
        echo "$(shasum -a 256 < "$f" | cut -d ' ' -f 1) $f"
    done
    # The package's lines for its two targets, and the script's for its binary and its signature: the flags it is built with.
    sed -n -E 's/^[[:space:]]*//; /^\/\/ swift-tools-version|^platforms:|[tT]arget\(name: "(CameraFeed|SillCameraExtension)"/p' Package.swift
    sed -n -E 's/^[[:space:]]*//; /^#/d; /--product SillCameraExtension|^lipo .*SillCameraExtension|--entitlements Packaging\/SillCameraExtension/p' Scripts/make-app.sh
}

if [ "$what" = list ]; then inputs "$@"; exit; fi
stamp="$(inputs "$@" | shasum -a 256 | cut -d ' ' -f 1)"
if ! [[ "$stamp" =~ ^[0-9a-f]{64}$ ]]; then echo "error: no stamp for Sill Camera ('$stamp')" >&2; exit 1; fi
if [ "$what" = write ]; then
    /usr/libexec/PlistBuddy -c "Add :SillCameraStamp string $stamp" "$plist"
    if [ "$(/usr/libexec/PlistBuddy -c 'Print :SillCameraStamp' "$plist")" != "$stamp" ]; then
        echo "error: $plist did not take Sill Camera's stamp" >&2; exit 1
    fi
fi
echo "$stamp"
