#!/bin/bash
# How the picture's frames meet the screen (iOSClient/FramePace.swift, docs/frame-pace-plan.md) on its own: what Sill
# asks the screen for and when, a second's count of its frames, and why the Mac streams slower than the screen.
#   Tests/checks/frame-pace/run.sh             compile and run the check
#   Tests/checks/frame-pace/run.sh --mutants   one-line mutants of FramePace.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/FramePace.swift iOSClient/FrameCushion.swift "$here/main.swift" -o "$out/check"
"$out/check"
