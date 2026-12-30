#!/bin/bash
# ShiftClick (iOSClient/KeyChords.swift): a hardware keyboard's Shift around a click while iPadOS types the characters, judged by the
# Mac's own rules (KeyStrokes).
#   Tests/checks/shift-click/run.sh             compile and run the check
#   Tests/checks/shift-click/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
