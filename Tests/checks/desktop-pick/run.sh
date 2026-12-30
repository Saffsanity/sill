#!/bin/bash
# Bring Windows to the Desktop (Noah, 2026-12-15; Sources/StreamProtocol/DesktopPick.swift, Sources/SillHost/DesktopBring.swift):
# the device's rules and words, when a launch is a plain pick, which Desktop and which window, where it goes and how it
# fills over a stand-in Mac, the Virtual Desktop's home, the lines, a test host's said apps, and 20,000 random windows.
# VirtualDesktopApps.swift, DesktopWindowLedger.swift and WindowRestore.swift compiled with it, never mutated here
# (Tests/checks/vd-apps and virtual-desktop check them); WindowPairs.swift too, mutated here.
#   Tests/checks/desktop-pick/run.sh             compile and run the check
#   Tests/checks/desktop-pick/run.sh --mutants   one-line mutants of DesktopPick.swift and DesktopBring.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/StreamProtocol/DesktopPick.swift Sources/SillHost/DesktopBring.swift Sources/SillHost/VirtualDesktopApps.swift \
    Sources/SillHost/DesktopWindowLedger.swift Sources/SillHost/WindowRestore.swift Sources/SillHost/WindowPairs.swift "$here/main.swift" -o "$out/check"
"$out/check"
