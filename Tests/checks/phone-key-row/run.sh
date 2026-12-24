#!/bin/bash
# PhoneKeyRow (iOSClient/PhoneKeyRow.swift), compiled with PhonePortraitLayout, whose row 3 it lays the caps
# across: the key row of a phone held upright and its switches, Arrow Keys (issue #287, PR #315) and Function Keys
# (issue #297), off by default; on, the arrows and F1 to F12 after shift in a row that slides and rests only with whole
# caps, each at least 44 pt wide, at every width a phone's arrangement has; how a slide ends, the fade, the dots,
# VoiceOver's actions, the words, the halves' second page; 20,000 random rows and slides against a model.
#   Tests/checks/phone-key-row/run.sh             compile and run the check
#   Tests/checks/phone-key-row/run.sh --mutants   one-line mutants of PhoneKeyRow.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/PhoneKeyRow.swift iOSClient/PhonePortraitLayout.swift "$here/main.swift" -o "$out/check"
"$out/check"
