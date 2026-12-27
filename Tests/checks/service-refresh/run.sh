#!/bin/bash
# ServiceRefresh (Sources/SillHost/ServiceRefresh.swift) on its own: when Sill for Mac sets its Bonjour
# registration again (a removal with no new one, a wake, a network change), the tries' waits and steps,
# the end of a series, the network's changes, the status at ready and the log's lines; its wiring in
# StreamServer.swift, StreamCoordinator.swift and TestHooks.swift read as text. `package` access needs
# -package-name.
#   Tests/checks/service-refresh/run.sh             compile and run the check
#   Tests/checks/service-refresh/run.sh --mutants   one-line mutants of the rule and its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/ServiceRefresh.swift "$here/main.swift" -o "$out/check"
"$out/check"
