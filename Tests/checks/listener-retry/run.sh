#!/bin/bash
# ListenerRetry (Sources/SillHost/ListenerRetry.swift) on its own: when a failed home listener is tried
# again (issue #318), what ends a run of failures, and the words; its wiring in StreamServer.swift,
# StreamCoordinator.swift and StatusText.swift read as text. Its `package` access needs -package-name.
#   Tests/checks/listener-retry/run.sh             compile and run the check
#   Tests/checks/listener-retry/run.sh --mutants   one-line mutants of the rule and its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/ListenerRetry.swift "$here/main.swift" -o "$out/check"
"$out/check"
