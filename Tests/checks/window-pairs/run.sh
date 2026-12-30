#!/bin/bash
# WindowPairs (Sources/SillHost/WindowPairs.swift): an app's windows matched one to one to Accessibility's, and the Virtual
# Desktop's way out and back with two windows of one app that both fill it, over a stand-in Mac (VirtualDesktopApps.moveAllOut
# and DesktopWindowLedger, compiled with it and never mutated); the coordinator's use of it, read as text.
#   Tests/checks/window-pairs/run.sh             compile and run the check
#   Tests/checks/window-pairs/run.sh --mutants   mutants of WindowPairs.swift and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/WindowPairs.swift Sources/SillHost/VirtualDesktopApps.swift Sources/SillHost/DesktopWindowLedger.swift \
    Sources/SillHost/WindowRestore.swift Sources/StreamProtocol/VirtualDesktopWords.swift "$here/main.swift" -o "$out/check"
"$out/check"
