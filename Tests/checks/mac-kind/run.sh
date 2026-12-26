#!/bin/bash
# What kind of Mac a Mac is: what it says of itself (MacKind, ThisMac: macOS's own table, asked for real), the optional field
# of kind 18 it says it in, what a device keeps of it (SavedMacs), and the shape it draws (MacIcon, each name looked up in
# this Mac's SF Symbols); and rules.py, that every Mac the iPhone and iPad app draws is drawn by it.
#   Tests/checks/mac-kind/run.sh             compile and run the check
#   Tests/checks/mac-kind/run.sh --mutants   one-place mutants of the files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root"
python3 "$here/../module.py" "$name" "$root" "$out/check"
