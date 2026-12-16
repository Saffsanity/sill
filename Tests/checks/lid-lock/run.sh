#!/bin/bash
# LidLock (Sources/SillHost/LidLock.swift) on its own: the closed lid's lock once a closing, the main display while no
# real screen works, the device's `lockOnSills`; and, read as text, their wiring and the release of Sill's display when
# the lid opens or the Mac is unlocked (StreamCoordinator.swift, PrivacyLock.swift, LidWatcher.swift).
#   Tests/checks/lid-lock/run.sh             compile and run the check
#   Tests/checks/lid-lock/run.sh --mutants   one-line mutants of LidLock.swift and the wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/LidLock.swift Sources/SillHost/CaptureRestart.swift Sources/SillHost/AnswerWithin.swift "$here/main.swift" -o "$out/check"
"$out/check"
