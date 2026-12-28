#!/bin/bash
# DevicePace (Sources/SillHost/DevicePace.swift) on its own: which frames of the stream a device that asks for fewer is sent, against a model of
# an encoder whose every second frame no later one needs.
#   Tests/checks/device-pace/run.sh             compile and run the check
#   Tests/checks/device-pace/run.sh --mutants   one-line mutants of DevicePace.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/DevicePace.swift "$here/main.swift" -o "$out/check"
"$out/check"
