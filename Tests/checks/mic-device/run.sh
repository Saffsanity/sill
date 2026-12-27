#!/bin/bash
# DeviceMicrophone (iOSClient/DeviceMicrophone.swift) on its own: this device's own rules for its microphone: a call whose
# end iOS never says, a route that won't settle, the auto-lock and the row's sentence about it.
#   Tests/checks/mic-device/run.sh             compile and run the check
#   Tests/checks/mic-device/run.sh --mutants   one-line mutants of DeviceMicrophone.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/DeviceMicrophone.swift "$here/main.swift" -o "$out/check"
"$out/check"
