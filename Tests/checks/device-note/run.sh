#!/bin/bash
# DeviceNote (Sources/SillHost/DeviceNote.swift), compiled with StreamProtocol (module.txt): a device's own line in the
# Mac's log, and its field on the wire (issue #472).
#   Tests/checks/device-note/run.sh             compile and run the check
#   Tests/checks/device-note/run.sh --mutants   one-line mutants of DeviceNote.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
