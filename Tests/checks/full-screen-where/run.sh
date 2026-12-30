#!/bin/bash
# Full Screen from a device goes to the display it is shown (Noah, 2026-12-24; Sources/SillHost/FullScreenWhere.swift): the
# way, the move and the full screen over a stand-in Mac, nothing half done, the Virtual Desktop's home, the lines, a test
# host's said apps, 20,000 random windows; and, read from the repository, that the host goes by it. DesktopBring.swift,
# VirtualDesktopApps.swift, DesktopWindowLedger.swift, WindowPairs.swift and WindowRestore.swift compiled with it, never mutated here.
#   Tests/checks/full-screen-where/run.sh             compile and run the check
#   Tests/checks/full-screen-where/run.sh --mutants   one-line mutants of FullScreenWhere.swift and of the host's use of it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/FullScreenWhere.swift Sources/SillHost/DesktopBring.swift Sources/SillHost/VirtualDesktopApps.swift \
    Sources/SillHost/DesktopWindowLedger.swift Sources/SillHost/WindowRestore.swift Sources/SillHost/WindowPairs.swift "$here/main.swift" -o "$out/check"
"$out/check"
