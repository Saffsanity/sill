#!/bin/bash
# Quick launch (QuickOpen, QuickOpenPolicy; iOSClient): the link and its pass, the shelf the widgets will read, which Mac a
# request may go to, what it asks there, what is remembered; and rules.py, what the sources around them keep to.
#   Tests/checks/quick-open/run.sh             compile and run the check
#   Tests/checks/quick-open/run.sh --mutants   one-place mutants of the checked files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O iOSClient/QuickOpen.swift iOSClient/QuickOpenPolicy.swift "$here/main.swift" -o "$out/check"
"$out/check"
python3 "$here/rules.py"
