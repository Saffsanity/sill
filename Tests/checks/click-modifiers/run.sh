#!/bin/bash
# ClickModifiers (iOSClient/KeyChords.swift): the key row's ctrl, opt, cmd and shift around a click on the picture, judged by the
# Mac's own rules (KeyStrokes), and the input view's use of it.
#   Tests/checks/click-modifiers/run.sh             compile and run the check
#   Tests/checks/click-modifiers/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
