#!/bin/bash
# PickPanel (Sources/SillHost/PickPanel.swift) on its own: where a device's Get Files from ‹Mac›… shows the Mac's Open
# panel: which display, its frame there, when the Mac goes back to the app before it, the log's lines.
#   Tests/checks/pick-panel/run.sh             compile and run the check
#   Tests/checks/pick-panel/run.sh --mutants   one-line mutants of PickPanel.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
