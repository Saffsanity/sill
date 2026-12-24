#!/bin/bash
# MicrophoneSetup (Sources/SillHost/MicrophoneSetup.swift; docs/microphone-plan.md §3.2, §8): Sill Microphone's
# states, words and the scripts macOS's administrator prompt runs. Runs nothing as root and installs nothing.
#   Tests/checks/mic-setup/run.sh             compile and run the check
#   Tests/checks/mic-setup/run.sh --mutants   one-line mutants of MicrophoneSetup.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
swiftc -O -package-name sill Sources/SillHost/MicrophoneSetup.swift "$here/main.swift" -o "$out/check"
"$out/check"
