#!/bin/bash
# TrackpadHapticPolicy (iOSClient/TrackpadHapticPolicy.swift): settings keys and defaults,
# Strength parsing/labels/scales, every Event x Strength mapping, disabled -> nil, intensity
# clamping, leftClick != rightClick distinction, and Settings Copy strings.
#   Tests/checks/trackpad-haptics/run.sh   compile and run the check
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
