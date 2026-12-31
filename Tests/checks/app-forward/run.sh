#!/bin/bash
# AppForward (Sources/SillHost/AppForward.swift): an app and its window brought forward for a device without Sill waiting with
# it; a stand-in app that answers late or never, and StreamCoordinator.swift read as text.
#   Tests/checks/app-forward/run.sh             compile and run the check
#   Tests/checks/app-forward/run.sh --mutants   one-line mutants of the rule and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/AppForward.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/StreamCoordinator.swift
