#!/bin/bash
# FunctionKeys (iOSClient/FunctionKeys.swift): F1 to F12 in the key row, with a Mac keyboard's icons (issue #297): what each
# cap is, what a tap and a hold press for each Mac and with Standard Function Keys, the touches (a quick tap, a hold, a slide
# of the row, two fingers, VoiceOver), and the words. What goes out is judged by the Mac's own rules (KeyStrokes,
# SpecialKeys), compiled beside it.
#   Tests/checks/function-keys/run.sh             compile and run the check
#   Tests/checks/function-keys/run.sh --mutants   one-line mutants of FunctionKeys.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
