#!/bin/bash
# Pairing over the USB cable with a question on the Mac: the rule in front of the ask rule, the questions waiting, what is
# refused and for how long, the switch's stored record and the words (Sources/SillHost/CableAsk.swift), with the device's
# side (iOSClient/CableAskPolicy.swift): when it asks by itself and what it makes of each answer.
# Compiled with the files in module.txt as one module (../module.py drops their `import StreamProtocol`).
#   Tests/checks/cable-ask/run.sh             compile and run the check
#   Tests/checks/cable-ask/run.sh --mutants   one-line mutants of both files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
