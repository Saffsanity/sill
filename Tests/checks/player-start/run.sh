#!/bin/bash
# PlayerStart (Sources/SillAudio/PlayerStart.swift): a player that cannot start, as headphones come or go, is said and never ends
# the app. A real AVAudioEngine rendering into memory: no audio device is opened.
#   Tests/checks/player-start/run.sh             compile and run the check
#   Tests/checks/player-start/run.sh --mutants   one-place mutants of the rule and of where it is used; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
swiftc -O Sources/SillAudio/PlayerStart.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient/AudioOutput.swift Sources/SillHost/SillMicrophoneFeed.swift
