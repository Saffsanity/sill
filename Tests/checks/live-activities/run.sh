#!/bin/bash
# Sill's Live Activities (LiveActivityPolicy.swift, LiveFace.swift; iOSClient): the switch and the ticks, which kinds a device has, what each lets
# go on and when it ends, Sill's one card event by event, and every word; and rules.py, that the app's sources carry it out so.
#   Tests/checks/live-activities/run.sh             compile and run the check
#   Tests/checks/live-activities/run.sh --mutants   one-place mutants of the checked files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O iOSClient/LiveActivityPolicy.swift iOSClient/LiveFace.swift iOSClient/MacIcon.swift "$here/main.swift" -o "$out/check"
"$out/check"
python3 "$here/rules.py"
