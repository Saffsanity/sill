#!/bin/bash
# Trackpad Only's layout, laptop widgets, app switcher hold and per-Mac choice (iOSClient/), with DuoPosture.swift.
#   Tests/checks/trackpad-only-duo/run.sh   compile and run the check
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
"$here/build.sh" "$root" "$out/check" || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
