#!/bin/bash
# DisplayFacts (Sources/SillHost/DisplayFacts.swift) on its own: what a change of Sill's own display did to this Mac's
# screens, in the log's words (issues #333 and #380).
#   Tests/checks/display-facts/run.sh             compile and run the check
#   Tests/checks/display-facts/run.sh --mutants   one-line mutants of DisplayFacts.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/DisplayFacts.swift "$here/main.swift" -o "$out/check"
"$out/check"
