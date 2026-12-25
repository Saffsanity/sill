#!/bin/bash
# DirectRest, DirectUse and DirectWirelessWords (Sources/SillHost/DirectRest.swift) on their own: when Direct Wireless
# Connection rests and is offered again, when Sill for Mac says it isn't used, and the words; the wiring in
# StreamServer.swift, StreamCoordinator.swift and Sill.app read as text. Its `package` access needs -package-name.
#   Tests/checks/direct-rest/run.sh             compile and run the check
#   Tests/checks/direct-rest/run.sh --mutants   one-line mutants of the rules and their wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/DirectRest.swift "$here/main.swift" -o "$out/check"
"$out/check"
