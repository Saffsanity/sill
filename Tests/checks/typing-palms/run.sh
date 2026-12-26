#!/bin/bash
# TypingPalms (iOSClient/TypingPalms.swift): hands at rest on the trackpad under Sill's own keyboard (issue #403): which
# fingers there click, which only move the pointer, and which do nothing.
#   Tests/checks/typing-palms/run.sh             compile and run the check
#   Tests/checks/typing-palms/run.sh --mutants   one-line mutants of TypingPalms.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
