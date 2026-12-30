#!/bin/bash
# How long a frame takes on the Mac, in its parts (Sources/SillHost/EncodeTimes.swift), with CappedFrames, which stamps when
# macOS handed it over, and Stats, which adds the parts up; as one module (module.txt).
#   Tests/checks/encode-times/run.sh             compile and run the check
#   Tests/checks/encode-times/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
