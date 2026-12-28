#!/bin/bash
# Trials (iOSClient/Trials.swift): what to try by hand in a test build, and what was said of it. The list and which trial
# comes next, the answers and what is still to send, the files' names and both files' form (fixtures/, which
# Scripts/trials.py writes and reads on the other side), the words; then rules.py: how Scripts/trials.py reads steps, and
# that a Release build has none of it.
#   Tests/checks/trials/run.sh             compile and run the check
#   Tests/checks/trials/run.sh --mutants   mutants of Trials.swift, trials.py and what keeps it out of Release
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root"
python3 "$here/../module.py" "$name" "$root" "$out/check"
