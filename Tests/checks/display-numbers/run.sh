#!/bin/bash
# DisplayNumbers (Sources/SillHost/DisplayNumbers.swift) on its own: which display has Sill's number (issue #357), over a model
# of how macOS gives them out, with the night of 2026-11-12 and a dock out and in again replayed.
#   Tests/checks/display-numbers/run.sh             compile and run the check
#   Tests/checks/display-numbers/run.sh --mutants   one-line mutants of DisplayNumbers.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/DisplayNumbers.swift "$here/main.swift" -o "$out/check"
"$out/check"
