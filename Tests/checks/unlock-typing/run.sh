#!/bin/bash
# UnlockTyping (Sources/StreamProtocol/UnlockTyping.swift; docs/unlock-biometric-plan.md): kind 51, a device's
# Unlock with Face ID, which the Mac types at its own lock screen only if it is locked at that very moment. The
# Mac's decision against an oracle over every combination; LockPolicy.lockScreenUpNow (its fresh witnesses,
# nothing unknown counting as locked); the keys typed and the HID flags they leave; the password's rule beside
# the device's (UnlockPolicy); every result's raw value and its note on the device; the JSON; and a model of the
# race (the device's view of the lock 2 s and a link's delay behind a real unlock): typing from the device lands
# keys after an unlock, the Mac's decision never does.
# Compiled with the files in module.txt as one module (../module.py drops their `import StreamProtocol`).
#   Tests/checks/unlock-typing/run.sh             compile and run the check
#   Tests/checks/unlock-typing/run.sh --mutants   one-line mutants of UnlockTyping.swift and lockScreenUpNow; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
