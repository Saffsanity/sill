#!/bin/bash
# SystemDots (iOSClient/SystemDots.swift), with DuoPosture's poses: when Sill asks iOS to hide its status bar, never while the
# microphone or the camera runs for the Mac, so that iOS's own dot shows; what the bar then takes of the screen.
#   Tests/checks/system-dots/run.sh             compile and run the check
#   Tests/checks/system-dots/run.sh --mutants   one-line mutants of SystemDots.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
