#!/bin/bash
# Stats for Nerds (iOSClient/StatsForNerds.swift, docs/stats-plan.md) on its own: where the overlay sits in every pose
# and both sizes, never over what it keeps off and never off its area (by hand, the drafts' rectangles, then 50,000
# random cases against an oracle); the Copy button's text and what it provably leaves out; an older Mac's rows; the
# ask's table; the words' numbers; the microphone's section, its level (iOSClient/MicrophoneLevel.swift) and its meter
# (iOSClient/MicrophoneMeter.swift), which measures nothing while none is on screen.
#   Tests/checks/stats-for-nerds/run.sh             compile and run the check
#   Tests/checks/stats-for-nerds/run.sh --mutants   one-line mutants of the three files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/StatsForNerds.swift iOSClient/MicrophoneLevel.swift iOSClient/MicrophoneMeter.swift iOSClient/FramePace.swift iOSClient/FrameCushion.swift "$here/main.swift" -o "$out/check"
alone   # a run loop's turns of 0.05 s
"$out/check"
