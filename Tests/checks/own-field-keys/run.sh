#!/bin/bash
# OwnField (iOSClient/OwnFieldKeys.swift): Sill's own text fields typed on Laptop Keyboard. Whose a key is, the Mac's or a field's;
# what each key does in a field; the cursor; when the keys come and go; where they stand; and the wiring as text.
#   Tests/checks/own-field-keys/run.sh             compile and run the check
#   Tests/checks/own-field-keys/run.sh --mutants   one-line mutants of the rules and of their wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
