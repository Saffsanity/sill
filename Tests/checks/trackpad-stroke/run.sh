#!/bin/bash
# TrackpadStroke and TrackpadPalmGuard (iOSClient): taps, tap-drag, two-finger taps and the edge band.
#   Tests/checks/trackpad-stroke/run.sh             compile and run the check
#   Tests/checks/trackpad-stroke/run.sh --mutants   one-line mutants of both files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
"$here/build.sh" "$root" "$out/check" || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
