#!/bin/bash
# Scripts/harness-photos/photos.py's own rules, with a made-up list of simulators: Python only, no simulator is
# looked at, booted or photographed, nothing is built.
#   Tests/checks/harness-photos/run.sh             check the rules and every cases file
#   Tests/checks/harness-photos/run.sh --mutants   one-place mutants of photos.py; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root" Scripts/harness-photos/photos.py
