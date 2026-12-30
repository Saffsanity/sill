#!/bin/bash
# ForwardWait (Sources/SillHost/ForwardWait.swift): what a device's input waits for while the streamed window's app comes to
# the front; random activations looked at as the coordinator does, and StreamCoordinator.swift's use of it, read as text.
#   Tests/checks/forward-wait/run.sh             compile and run the check
#   Tests/checks/forward-wait/run.sh --mutants   one-line mutants of the rule and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/ForwardWait.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/StreamCoordinator.swift
