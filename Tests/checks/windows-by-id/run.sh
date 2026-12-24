#!/bin/bash
# WindowsByID (Sources/StreamProtocol/WindowsByID.swift) on its own: a window listed twice ends neither Sill for Mac nor the
# app on the device (issue #380).
#   Tests/checks/windows-by-id/run.sh             compile and run the check
#   Tests/checks/windows-by-id/run.sh --mutants   mutants of WindowsByID.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/StreamProtocol/WindowsByID.swift "$here/main.swift" -o "$out/check"
"$out/check"
