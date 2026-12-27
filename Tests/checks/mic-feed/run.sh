#!/bin/bash
# What Sill Microphone's feed does when its sound engine says that its configuration changed (MicrophoneFeedPolicy), and
# the log's one line on whether an app hears the device (MicrophoneWatch): docs/microphone-plan.md §16.
# Compiled with the files in module.txt as one module (../module.py).
#   Tests/checks/mic-feed/run.sh             compile and run the check
#   Tests/checks/mic-feed/run.sh --mutants   one-line mutants of the two files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
