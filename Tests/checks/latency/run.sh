#!/bin/bash
# The latency test's code in the picture and its arithmetic (Sources/StreamProtocol/LatencyCode.swift, iOSClient/LatencyMath.swift,
# docs/latency-plan.md) on their own: no picture is encoded, no display, no device.
#   Tests/checks/latency/run.sh             compile and run the check
#   Tests/checks/latency/run.sh --mutants   one-line mutants of the two files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O -D DEBUG Sources/StreamProtocol/LatencyCode.swift iOSClient/LatencyMath.swift "$here/main.swift" -o "$out/check"
"$out/check"
