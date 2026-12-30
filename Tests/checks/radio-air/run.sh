#!/bin/bash
# RadioAir and PeerWiFi (Sources/SillHost/RadioAir.swift), with what reads them of the Mac (RadioWatch.swift), as one module
# (module.txt): whether the Mac's radio leaves its Wi-Fi channel for peer-to-peer Wi-Fi.
#   Tests/checks/radio-air/run.sh             compile and run the check
#   Tests/checks/radio-air/run.sh --mutants   one-line mutants of RadioAir.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
