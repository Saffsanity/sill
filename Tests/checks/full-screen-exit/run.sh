#!/bin/bash
# The watched window leaves the Mac's full screen (FullScreenExit): what macOS shows in its place is not its next tab, it
# stays listed until it is back, its picture is made again once it rests, and a start macOS refuses is tried again.
#   Tests/checks/full-screen-exit/run.sh             compile and run the check
#   Tests/checks/full-screen-exit/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
