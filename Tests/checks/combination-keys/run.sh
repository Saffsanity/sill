#!/bin/bash
# A combination by its key's character (InputEvent.combination): the device's side (iOSClient/KeyChords.swift, RowTyping.swift) and
# the Mac's (Sources/SillHost/CombinationKeys.swift) on nine of Apple's keyboard layouts, kept in layouts.json as UCKeyTranslate gave
# them on macOS 27.3 (key: plain, Shift, Option, both, with ⌘). Nothing of this Mac is read.
#   Tests/checks/combination-keys/run.sh             compile and run the check
#   Tests/checks/combination-keys/run.sh --mutants   one-line mutants; each must fail it (60 s and 2 GB a run at the most)
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
# Beside others: its clock only stops a run that never ends, after 60 s.
python3 "$here/../module.py" "$name" "$root" "$out/check"
