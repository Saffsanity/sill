#!/bin/bash
# BackgroundStay (iOSClient/BackgroundStay.swift) on its own: Stay Connected in the Background, on unless turned off
# (Noah, 2026-12-22): a choice made by hand kept either way, a launch argument's string (a child run), when iOS is asked
# for time, and the words.
#   Tests/checks/background-stay/run.sh             compile and run the check
#   Tests/checks/background-stay/run.sh --mutants   one-line mutants of BackgroundStay.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/BackgroundStay.swift "$here/main.swift" -o "$out/check"
"$out/check"
