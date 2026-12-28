#!/bin/bash
# The private calls that Sill's keys lean on, looked up by name on the Mac this runs on (look.py): never called. See docs/PRIVATE-CALLS.md.
#   Tests/checks/private-calls/run.sh             look them up
#   Tests/checks/private-calls/run.sh --mutants   the look itself: a name no macOS has, a source that names another
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/look.py" "$root"
