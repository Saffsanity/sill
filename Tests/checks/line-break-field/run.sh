#!/bin/bash
# LineBreakField (Sources/SillHost/LineBreakField.swift; Dictated Line Breaks, kind 56): whether the field that
# has the Mac's keyboard takes ⇧Return as a new line (a chat box of an app it knows), the field's number, what a
# host answers to an ask and whether it types a guarded edit; and kind 56 itself (DictatedBreak).
# Compiled with the files in module.txt as one module.
#   Tests/checks/line-break-field/run.sh             compile and run the check
#   Tests/checks/line-break-field/run.sh --mutants   one-line mutants of LineBreakField.swift and DictatedBreaks.swift
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
