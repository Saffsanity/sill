#!/bin/bash
# SpecialKeys (Sources/SillHost/SpecialKeys.swift) and SpecialKey (Sources/StreamProtocol): a device's press of a key of an
# Apple keyboard's function row as its icon says (issue #297), as the events that key posts on the Mac: the twelve names of
# the wire, each key's code or button against CoreGraphics' own events and ev_keymap.h's numbers, the flags its down and its
# up carry. Events are made here and read back, never posted.
#   Tests/checks/special-keys/run.sh             compile and run the check
#   Tests/checks/special-keys/run.sh --mutants   one-line mutants of the two files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
