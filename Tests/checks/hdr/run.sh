#!/bin/bash
# HDR on the Virtual Desktop (a trial): the Mac's rules (Sources/SillHost/HDRPolicy.swift), the choice, the notice, the
# levers and every sentence (Sources/StreamProtocol/HDR.swift), which devices show it (HDRDevices.swift), and, read from the repository, where the host uses them.
# Compiled with the files in module.txt as one module.
#   Tests/checks/hdr/run.sh             compile and run the check
#   Tests/checks/hdr/run.sh --mutants   one-line mutants of the three; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
