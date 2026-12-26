#!/bin/bash
# StreamRate (Sources/SillHost/StreamRate.swift) on its own: the rate a stream runs at, what holds it under the rate its
# devices ask, and how often ScreenCaptureKit is asked for a frame, against a model of it with the one constant Noah's
# Sill.log shows.
#   Tests/checks/stream-rate/run.sh             compile and run the check
#   Tests/checks/stream-rate/run.sh --mutants   one-line mutants of StreamRate.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/StreamRate.swift "$here/main.swift" -o "$out/check"
"$out/check"
