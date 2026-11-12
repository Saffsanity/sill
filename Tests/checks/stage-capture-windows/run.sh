#!/bin/bash
# StageCaptureWindows (Sources/SillHost/StageCaptureWindows.swift), which windows a window staged on Sill's
# virtual display may show (issue #331): its app's filter while it is the only copy of its app running, else
# this process's own windows by ID (a second copy of an app streamed blank: ScreenCaptureKit's app filter goes by
# the bundle identifier), the selected window always among them, with set comparison for the catalog's restarts.
#   Tests/checks/stage-capture-windows/run.sh             compile and run
#   Tests/checks/stage-capture-windows/run.sh --mutants   one-line mutants of StageCaptureWindows.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
swiftc -O Sources/SillHost/StageCaptureWindows.swift "$here/main.swift" -o "$out/check"
"$out/check"
