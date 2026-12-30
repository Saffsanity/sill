#!/bin/bash
# SoundTries (Sources/SillAudio/SoundTries.swift) on its own, and where AudioOutput uses it: the Mac's sound on a device tried again
# after a start that failed (a headset just come or gone, a call), and never by itself while no sound comes.
#   Tests/checks/sound-tries/run.sh             compile and run the check
#   Tests/checks/sound-tries/run.sh --mutants   one-place mutants of the rule and of where it is used; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
swiftc -O Sources/SillAudio/SoundTries.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient/AudioOutput.swift
