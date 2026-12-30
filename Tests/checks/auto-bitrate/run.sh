#!/bin/bash
# Automatic Quality's rule and its reading of a connection (docs/auto-bitrate-plan.md), by themselves and against the pacing on made-up links.
#   Tests/checks/auto-bitrate/run.sh             compile and run the check
#   Tests/checks/auto-bitrate/run.sh --mutants   one-line mutants of AutoBitrate.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
