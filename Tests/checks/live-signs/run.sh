#!/bin/bash
# LiveSigns (iOSClient/LiveSigns.swift): where the signs that this device's camera and microphone are live on the Mac stand
# among the chips over the picture, compiled with StreamProtocol (module.txt).
#   Tests/checks/live-signs/run.sh             compile and run the check
#   Tests/checks/live-signs/run.sh --mutants   one-line mutants of LiveSigns.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
