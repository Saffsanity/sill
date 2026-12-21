#!/bin/bash
# KeyEventFlags (Sources/SillHost/KeyEventFlags.swift): what a keyboard's own key event carries beside its modifiers, put
# back on a device's keys: fn on the function and navigation keys, fn and the numeric pad on the arrows (the Mac's own
# ⌃← and F11 look for it), and which key of a pair is down. The tables against the events CoreGraphics makes, which are
# made here and never posted; then the flags each key's up leaves, and random sessions of two devices.
#   Tests/checks/key-flags/run.sh             compile and run the check
#   Tests/checks/key-flags/run.sh --mutants   one-line mutants of KeyEventFlags.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
