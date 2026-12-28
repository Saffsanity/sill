#!/bin/bash
# The Macs in the menu of Sill's Home Screen icon (IconMenu): which, in which order, under which name and picture, what a tap
# asks for, and when a Mac counts as used (SavedMacs.used); and rules.py, what the sources around it keep to.
#   Tests/checks/icon-menu/run.sh             compile and run the check
#   Tests/checks/icon-menu/run.sh --mutants   one-place mutants of the files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root"
python3 "$here/../module.py" "$name" "$root" "$out/check"
