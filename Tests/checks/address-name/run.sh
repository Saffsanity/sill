#!/bin/bash
# AddressNameEdit (Sources/SillMenuBar/AddressNameEdit.swift): Settings › Remote Access › Internet's Address name field
# (issue #511): what it shows, when what was typed is saved, what is wrong with it; and the pane's side of it read as text.
# Compiled with the files in module.txt as one module (../module.py).
#   Tests/checks/address-name/run.sh             compile and run the check
#   Tests/checks/address-name/run.sh --mutants   one-line mutants of the rule and the pane; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
