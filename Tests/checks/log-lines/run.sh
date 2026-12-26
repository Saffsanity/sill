#!/bin/bash
# What Sill's log says of each ask of macOS's capture service, and why a device is told whether the cursor is in a text field.
#   Tests/checks/log-lines/run.sh             read the way both take through the source, compile and run the check
#   Tests/checks/log-lines/run.sh --mutants   one-place mutants of the source; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 -I "$here/scan.py" "$root"
python3 "$here/../module.py" "$name" "$root" "$out/check"
