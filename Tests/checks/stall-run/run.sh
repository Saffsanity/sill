#!/bin/bash
# StallRun (Sources/SillHost/StallRun.swift) on its own: devices' connections that never finish their TLS handshake one
# after another (issue #314): what counts, when it is said and the listener replaced, what ends a run, the words; and its
# wiring in Door.swift, StreamServer.swift, RemoteAccess.swift and StatusText.swift read as text (under the folder
# SILL_CHECK_ROOT names, for the mutants; the repository otherwise). Its `package` access needs -package-name.
#   Tests/checks/stall-run/run.sh             compile and run the check
#   Tests/checks/stall-run/run.sh --mutants   one-line mutants of the rule and its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/StallRun.swift "$here/main.swift" -o "$out/check"
"$out/check"
