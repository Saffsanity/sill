#!/bin/bash
# Connection Test's rules (Sources/StreamProtocol/ConnectionTest*.swift, docs/connection-test-plan.md) on their own: verdicts,
# the weak spot, the advice, what is skipped, the words, the copied text's privacy, the Mac's turn and the messages. Nothing is
# sent or measured.
#   Tests/checks/connection-test/run.sh             compile and run the check
#   Tests/checks/connection-test/run.sh --mutants   one-line mutants of the three files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O -wmo Sources/StreamProtocol/*.swift "$here/main.swift" -o "$out/check"
"$out/check"
