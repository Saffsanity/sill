#!/bin/bash
# Automatic Frame Rate's rule (docs/auto-frame-rate-plan.md), against its model in Python (model.py), the measured runs and Noah's log.
#   Tests/checks/auto-rate/run.sh             write the model's connections, compile and run the check
#   Tests/checks/auto-rate/run.sh --mutants   one-line mutants of AutoFrameRate.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
python3 "$here/model.py" "$out"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root" "$out/links.txt"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check" "$here" "$out/links.txt"
