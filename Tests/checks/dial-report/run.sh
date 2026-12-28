#!/bin/bash
# DialReport (iOSClient/DialReport.swift), issue #525: which way a remote connection went, in the words under a dial that
# failed and in the text Copy takes: every way's words, the reporter's case, the whole report, and that it names nobody.
#   Tests/checks/dial-report/run.sh             compile and run the check
#   Tests/checks/dial-report/run.sh --mutants   one-line mutants of DialReport.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
