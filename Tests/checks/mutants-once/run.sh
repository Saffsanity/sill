#!/bin/bash
# The runner that gives a check's mutants one build instead of one each (../mutants_once.py, ../swift_bodies.py).
#   Tests/checks/mutants-once/run.sh             its text rules, then the toy check in toy/ run both ways
#   Tests/checks/mutants-once/run.sh --mutants   one-place mutants of the two files; each must fail the text rules
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
alone   # time limits of seconds, and a start timed
python3 "$here/check.py" "$root/Tests/checks" ${1+"$@"}
