#!/bin/bash
# The Desktop button back from an app in the Mac's full screen (Noah, 2026-12-23): DesktopReturn, which displays a press goes
# back on, to which desktop, by what, and when it gives up; random sessions on a stand-in Mac's Spaces; and, read from the
# repository, that only the button's own message goes back.
# Compiled with the files in module.txt as one module.
#   Tests/checks/desktop-return/run.sh             compile and run the check
#   Tests/checks/desktop-return/run.sh --mutants   one-line mutants of DesktopReturn.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
