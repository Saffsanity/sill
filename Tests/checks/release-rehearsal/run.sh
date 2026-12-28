#!/bin/bash
# The release rehearsal's rules (Scripts/release-rehearsal/rehearse.py) and its script (Scripts/release-rehearsal.sh): each on
# a small tree made for it in a temporary folder, the script with stand-ins for everything that builds, signs or judges.
# Nothing of Sill is built, signed, installed or run, and nothing reaches Apple or GitHub.
#   Tests/checks/release-rehearsal/run.sh             run the check
#   Tests/checks/release-rehearsal/run.sh --mutants   one-place mutants of both files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root"
