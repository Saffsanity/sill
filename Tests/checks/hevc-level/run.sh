#!/bin/bash
# HEVCLevel (Sources/SillHost/HEVCLevel.swift) on its own: the level a stream declares, against what VideoToolbox's
# hardware encoder declared itself, and the rewrite of a VPS and an SPS, against sets that encoder made.
#   Tests/checks/hevc-level/run.sh             compile and run the check
#   Tests/checks/hevc-level/run.sh --mutants   one-line mutants of HEVCLevel.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O Sources/SillHost/HEVCLevel.swift "$here/main.swift" -o "$out/check"
if otool -L "$out/check" | grep -q VideoToolbox; then echo "REFUSED: $out/check links VideoToolbox"; exit 1; fi
"$out/check"
