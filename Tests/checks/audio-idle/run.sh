#!/bin/bash
# AudioIdle (Sources/SillHost/AudioIdle.swift) with AudioSourceRule, on their own: when the Mac's sound is captured while
# devices are connected and none hears it, and when it is again.
#   Tests/checks/audio-idle/run.sh             compile and run the check
#   Tests/checks/audio-idle/run.sh --mutants   one-place mutants of the rule and of where it is used; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
swiftc -O Sources/SillHost/AudioIdle.swift Sources/SillHost/AudioSourceRule.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/StreamServer.swift Sources/SillHost/StreamCoordinator.swift
