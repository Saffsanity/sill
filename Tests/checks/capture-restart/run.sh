#!/bin/bash
# CaptureRestart, AnswerWithin and CaptureStart (Sources/SillHost) on their own: when macOS stops the screen capture by itself, the
# host starts again what streamed, how soon and how often, when it gives up and what it says; and a framework call
# waited for at most so long (a capture service that stopped answering left the coordinator's switch waiting for good,
# 2026-11-29), and a stop at every moment of a capture's start (#646). Pure: no capture, no encoder, no network.
#   Tests/checks/capture-restart/run.sh             compile and run the check
#   Tests/checks/capture-restart/run.sh --mutants   one-place mutants of the three files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "${@:2}"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/CaptureRestart.swift Sources/SillHost/AnswerWithin.swift Sources/SillHost/CaptureStart.swift "$here/main.swift" -o "$out/check"
alone   # waits of a few tenths of a second, given up in time
"$out/check"
