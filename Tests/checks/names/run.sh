#!/bin/bash
# Names for Macs and devices, given from either side (docs/names-plan.md): NameRules (the wire's cleaning, the
# Mac's 63 bytes, a device's own name), DeviceNames (what the Mac calls each device, taken only from a paired key),
# MacNameWords, CustomDeviceName and MacTitles (what the device sends and calls each Mac), and the wire's two new
# optional fields; then 20,000 random histories against the invariants.
#   Tests/checks/names/run.sh             compile and run the check
#   Tests/checks/names/run.sh --mutants   one-line mutants of the rules; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
