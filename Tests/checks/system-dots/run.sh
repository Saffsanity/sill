#!/bin/bash
# SystemDots (iOSClient/SystemDots.swift), with DuoPosture's poses: what of Sill makes way for what iOS draws on the iPhone Duo
# while the microphone or a camera runs, and the bar sideways parted around the inner display's camera (BarParting).
#   Tests/checks/system-dots/run.sh             compile and run the check
#   Tests/checks/system-dots/run.sh --mutants   one-line mutants of SystemDots.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
