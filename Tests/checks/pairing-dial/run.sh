#!/bin/bash
# RemoteConnector's pairing dial (iOSClient/RemoteConnector.swift), live on loopback: a code's addresses one at a time, each
# with its own limit, so one that connects and never answers does not hold the pairing.
#   Tests/checks/pairing-dial/run.sh             compile and run the check
#   Tests/checks/pairing-dial/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
