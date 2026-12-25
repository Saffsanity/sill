#!/bin/bash
# StageCaptureWindows (Sources/SillHost/StageCaptureWindows.swift, with CatalogWindows.swift for macOS's own
# interface), what a window staged on Sill's virtual display is captured with (issue #331): its app's filter while
# it is the only copy of its app running; with another process of its bundle identifier running (ScreenCaptureKit's
# app filter goes by the bundle identifier and left that copy blank), the whole of Sill's display but Sill's own
# windows and macOS's own interface, which no window of the copy coming or going changes (no restart for a menu).
#   Tests/checks/stage-capture-windows/run.sh             compile and run
#   Tests/checks/stage-capture-windows/run.sh --mutants   one-line mutants of StageCaptureWindows.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
swiftc -O Sources/SillHost/StageCaptureWindows.swift Sources/SillHost/CatalogWindows.swift Sources/SillHost/MacSpaces.swift "$here/main.swift" -o "$out/check"
"$out/check"
