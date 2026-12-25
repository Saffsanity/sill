#!/bin/bash
# ScrollMark (Sources/SillHost/ScrollMark.swift), issue #334: which way the fingers went on a device's scroll, as the Mac's apps
# read it for a swipe. Builds events and reads them back through AppKit; posts none.
#   Tests/checks/scroll-mark/run.sh             compile and run the check
#   Tests/checks/scroll-mark/run.sh --mutants   one-line mutants of ScrollMark.swift and what a device says; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
