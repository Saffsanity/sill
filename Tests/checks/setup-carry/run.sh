#!/bin/bash
# What a new person picked in the first-time setup on its way to a Mac (Noah, 2026-12-26; docs/first-run-setup-plan.md): main.swift,
# the rules of both sides (SetupCarry) with the host's whitelist (DeviceSettings.accepted), and whole stories of devices and Macs;
# rules.py, the text that carries them out: only an app that saves says what nobody chose, an answer taken is always written, a
# device sends it marked and to a Mac it has proven, once a connection.
#   Tests/checks/setup-carry/run.sh             compile and run the check
#   Tests/checks/setup-carry/run.sh --mutants   one-line mutants of the files it reads; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
python3 "$here/rules.py" "$root"
python3 "$here/../module.py" "$name" "$root" "$out/check"
