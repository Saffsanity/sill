#!/bin/bash
# KeyboardTrapRules (iOSClient/KeyboardTrapRules.swift) on its own: the keyboard trap's rules. When its display link runs
# (never with Debug Mode off, never at rest), what a refresh writes (only what changed), which of the console's lines go into
# the record (never one with what was typed), what a trim keeps (the seconds round each mark), a mark's video; the wiring as
# text; then the reader (Scripts/keyboard-record.py) on a sample record the check writes, so both keep to one format.
#   Tests/checks/keyboard-trap/run.sh             compile and run the check, then the reader on its sample
#   Tests/checks/keyboard-trap/run.sh --mutants   one-line mutants of KeyboardTrapRules.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O -D DEBUG iOSClient/KeyboardTrapRules.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient "$out"
python3 "$here/reader.py" "$root/Scripts/keyboard-record.py" "$out/sample.log"
