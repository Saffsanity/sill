#!/bin/bash
# Open Apps on the Virtual Desktop (Sources/SillHost/VirtualDesktopApps.swift; Noah, 2026-11-29): where a launch from a
# device's Apps list goes, which of an app's windows comes and where, its way over and back over a stand-in Mac, the wait
# for a first window, the lines, a test host's said apps (SILL_TEST_VD_APPS), the words of both apps (VirtualDesktopWords),
# 20,000 random windows placed and 2,000 random sessions. DesktopWindowLedger.swift and WindowRestore.swift compiled with it
# (the book, `place`, `isOn`, Access), never mutated.
#   Tests/checks/vd-apps/run.sh             compile and run the check
#   Tests/checks/vd-apps/run.sh --mutants   one-line mutants of VirtualDesktopApps.swift and its words; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/VirtualDesktopApps.swift Sources/SillHost/DesktopWindowLedger.swift \
    Sources/SillHost/WindowRestore.swift Sources/StreamProtocol/VirtualDesktopWords.swift "$here/main.swift" -o "$out/check"
"$out/check"
