#!/bin/bash
# InputSourceSwitch (Sources/SillHost/InputSourceSwitch.swift), issue #482: which of the Mac's input sources a device's
# keyboard switch chooses, by its language or as the Mac's own Caps Lock, and how (the Mac's shortcut, or a selection);
# the shortcut's events and the time between them; the log line; the TEST ONLY table; 4,000 random Macs and iPads.
#   Tests/checks/input-source-switch/run.sh             compile and run the check
#   Tests/checks/input-source-switch/run.sh --mutants   one-line mutants of InputSourceSwitch.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
