#!/bin/bash
# Sill Microphone (Sources/SillMicrophone/SillMicrophone.c; docs/microphone-plan.md §3.2, §10.1): the Audio Server
# Plug-in's C against a stand-in Host, with clang and no audio server. Never loads it into the system's.
#   Tests/checks/mic-plugin/run.sh             compile and run the check
#   Tests/checks/mic-plugin/run.sh --mutants   one-line mutants of SillMicrophone.c; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
clang -std=c11 -O1 -Wall -Wextra -Wno-unused-parameter -Wno-four-char-constants \
    -DSILL_MICROPHONE_SOURCE="\"$root/Sources/SillMicrophone/SillMicrophone.c\"" \
    "$here/main.c" -framework CoreFoundation -o "$out/check"
"$out/check"
