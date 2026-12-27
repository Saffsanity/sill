#!/bin/bash
# Sill Camera's stamp (Scripts/camera-stamp.sh, docs/camera-plan.md §25): what it is built from and nothing else, so an
# update of Sill that leaves Sill Camera as it was keeps the installed one, and one that changes it replaces it. Run on
# copies of the sources in folders of its own; nothing is built, signed or installed.
#   Tests/checks/camera-stamp/run.sh             run the check
#   Tests/checks/camera-stamp/run.sh --mutants   one-place mutants of the script and of make-app.sh; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root"
