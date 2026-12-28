#!/bin/bash
# WindowSessionPolicy (iOSClient/WindowSessionPolicy.swift), issue #359: one window, one session: what a session does when its
# window goes out of sight or for good while Sill runs on; the reporter's evening beside 0.7.0's; 20,000 random lives.
#   Tests/checks/window-session/run.sh             compile and run the check
#   Tests/checks/window-session/run.sh --mutants   one-line mutants of WindowSessionPolicy.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
