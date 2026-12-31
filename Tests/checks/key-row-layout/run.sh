#!/bin/bash
# A key row of one's own (iOSClient/KeyRowLayout.swift, KeyRowKeys.swift, KeyRowStore.swift): the mockup's own answers on every
# device with every preset and through its edits (mockup.json), random rows, what each key sends, Sill's Own against the row as it
# was, what is saved. Compiled as one module (module.txt); rules.py reads the places the app hangs on it.
#   Tests/checks/key-row-layout/run.sh             compile and run the check
#   Tests/checks/key-row-layout/run.sh --mutants   one-line mutants; each must fail it (120 s and 2 GB a run at the most)
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root"
# Beside others: its clock only stops a run that never ends, after 120 s.
python3 "$here/../module.py" "$name" "$root" "$out/check"
