#!/bin/bash
# WindowOwn (Sources/SillHost/WindowOwn.swift) over WindowPairs: which of Accessibility's windows one of the Mac's is, so that
# Close from a device never closes another; random apps on several desktops; WindowSizer.swift's use of it, read as text.
#   Tests/checks/window-own/run.sh             compile and run the check
#   Tests/checks/window-own/run.sh --mutants   one-line mutants of the two files and of WindowSizer.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/WindowOwn.swift Sources/SillHost/WindowPairs.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/WindowSizer.swift
