#!/bin/bash
# The pictures Settings' App Icon group shows (iOSClient/AppIconPicker.swift, AppIconChoice.previewImageName):
# each Icon Composer document in Packaging/ (AppIcon.icon, AppIconCommunity.icon, …) rendered by Icon
# Composer's own tool, the squircle and the glass included, in its iOS Default look into
# iOSClient/Assets.xcassets/<name>Preview.imageset and its iOS Dark look into <name>PreviewDark.imageset
# (Settings shows the one that matches this device's Light or Dark Mode). Each is 288 pixels square (96 pt at
# 3x, the largest a tile grows to), turned from the tool's 16 bits a channel to 8 (Display P3 kept), which
# halves it. Run it after adding or changing a document, and commit what it writes; Tests/checks/app-icon
# checks each choice has both pictures, at that size and depth (docs/app-icons-plan.md).
#
#   Scripts/app-icon-previews.sh             render every document's two previews
#   Scripts/app-icon-previews.sh --looks DIR also every look (iOS and macOS: Default, Dark, ClearLight,
#                                            ClearDark, TintedLight, TintedDark) of each, 1024 px, into DIR
#
# Needs Xcode 26 or later (Icon Composer.app inside it); reads the documents, writes only those files.
set -euo pipefail
cd "$(dirname "$0")/.."

looks=""
case "${1:-}" in
    --looks) looks="${2:?--looks needs a folder}" ;;
    "") ;;
    *) echo "usage: $0 [--looks DIR]" >&2; exit 2 ;;
esac

ictool="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
[ -x "$ictool" ] || { echo "error: no Icon Composer in $(xcode-select -p)/../Applications (Xcode 26 or later)" >&2; exit 1; }
p3="/System/Library/ColorSync/Profiles/Display P3.icc"
[ -f "$p3" ] || { echo "error: no $p3" >&2; exit 1; }

# 96 pt at 3x: the tile's picture grows with the text size from 60 pt, up to the third accessibility size.
size=288
for doc in Packaging/*.icon; do
    name="$(basename "$doc" .icon)"
    for look in Default Dark; do
        set_name="${name}Preview"; [ "$look" = Dark ] && set_name="${name}PreviewDark"
        set_dir="iOSClient/Assets.xcassets/${set_name}.imageset"
        mkdir -p "$set_dir"
        png="$PWD/$set_dir/${set_name}.png"
        "$ictool" "$PWD/$doc" --export-image --output-file "$png" --platform iOS \
            --rendition "$look" --width "$size" --height "$size" --scale 1 >/dev/null
        # ictool writes 16 bits a channel in Display P3; matched to the same profile, sips writes 8.
        sips -m "$p3" "$png" --out "$png" >/dev/null
        cat > "$set_dir/Contents.json" <<JSON
{
  "images" : [
    {
      "filename" : "${set_name}.png",
      "idiom" : "universal"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
JSON
        echo "$set_dir/${set_name}.png"
    done
    if [ -n "$looks" ]; then
        mkdir -p "$looks/$name"
        for platform in iOS macOS; do
            for rendition in Default Dark ClearLight ClearDark TintedLight TintedDark; do
                "$ictool" "$PWD/$doc" --export-image --output-file "$looks/$name/$platform-$rendition.png" \
                    --platform "$platform" --rendition "$rendition" --width 1024 --height 1024 --scale 1 >/dev/null
            done
        done
        echo "$looks/$name: 12 looks"
    fi
done
