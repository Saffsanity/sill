#!/bin/bash
# DictationRecord (iOSClient/DictationRecord.swift; Dictated Line Breaks, DEBUG builds only): the shape of what the
# text system sends, never a character of it, and a Release build without any of it (release.py).
#   Tests/checks/dictation-record/run.sh             compile and run the check, then release.py
#   Tests/checks/dictation-record/run.sh --mutants   its mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check" || exit 1
python3 "$here/release.py" "$root"
