#!/bin/bash
# TrackpadPointer (Sources/SillHost), where the input of a device that is only the Mac's trackpad lands (kind 51,
# issue #551): at the Mac's own pointer, moved by InputEvent.nudge across the Mac's displays.
#   Tests/checks/trackpad-pointer/run.sh             compile and run the check
#   Tests/checks/trackpad-pointer/run.sh --mutants   one-line mutants of TrackpadPointer.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
"$here/build.sh" "$root" "$out/check" || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
