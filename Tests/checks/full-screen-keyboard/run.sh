#!/bin/bash
# FullScreenKeyboard (iOSClient/FullScreenKeyboard.swift): the device's keyboard in Full Screen by a swipe in from the right
# edge (issue #528): its band and corners, through EdgeSwipe's rule as RevealEdgePan feeds it; when the swipe does its work;
# where the row of keys, the black under it and the picture go on every screen; the words.
#   Tests/checks/full-screen-keyboard/run.sh             compile and run the check
#   Tests/checks/full-screen-keyboard/run.sh --mutants   one-line mutants of FullScreenKeyboard.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
