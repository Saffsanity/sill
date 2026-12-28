#!/bin/bash
# SoundKey (iOSClient/SoundKey.swift): the key row's Sound, compiled with the settings ledger and StreamProtocol (module.txt),
# so what a tap asks is followed to the Mac's answer; and the few places the app hangs on it (rules.py reads the source).
#   Tests/checks/sound-key/run.sh             compile and run the check
#   Tests/checks/sound-key/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root"
python3 "$here/../module.py" "$name" "$root" "$out/check"
