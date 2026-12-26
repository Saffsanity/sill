#!/bin/bash
# MacTrust (iOSClient/MacTrust.swift): what a device does for the Mac at the other end is decided by the device's own
# record of having paired with it, the key its connection showed, never by the Mac's word. Every message kind both ways,
# the Mac's kind 16 as it is read, what each feature then does, which Mac the camera and the microphone are on for; then a
# Mac on loopback, over the real TLS, that says it is paired and is not: what it gets, and what it changes.
# Compiled with the files in module.txt as one module.
#   Tests/checks/mac-trust/run.sh             compile and run the check
#   Tests/checks/mac-trust/run.sh --mutants   one-line mutants of MacTrust.swift and SessionLink's door; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
