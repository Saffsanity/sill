#!/bin/bash
# The keys after a keyboard switch on an iPad, or after a Caps Lock that switched nothing (KeyboardSwitchWait,
# iOSClient/TextComposition.swift): the first ones after a switch to Chinese are the iPad's (#513), and a held one repeats
# on the Mac from its first repeat on, in each of Caps Lock's four choices (#534's defect). A scripted iPad (ipad.swift)
# into the Mac's KeyStrokes and KeyRepeat, then 6,000 random sessions.
#   Tests/checks/keyboard-switch/run.sh             compile and run the check
#   Tests/checks/keyboard-switch/run.sh --mutants   one-line mutants of the rules; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
