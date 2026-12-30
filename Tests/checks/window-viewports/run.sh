#!/bin/bash
# WindowViewports (Sources/SillHost/WindowViewports.swift) on its own: whose viewport the streamed window is sized to, and whose
# once that device leaves; 20,000 random comings and goings against the rule said another way; and that StreamCoordinator.swift,
# read as text, goes by it.
#   Tests/checks/window-viewports/run.sh             compile and run the check
#   Tests/checks/window-viewports/run.sh --mutants   one-line mutants of WindowViewports.swift and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/WindowViewports.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/StreamCoordinator.swift
