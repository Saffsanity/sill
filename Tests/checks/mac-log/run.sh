#!/bin/bash
# The readers of macOS's own log (Scripts/capture-check/macos.py, Scripts/keyboard-check/macos.py) and what they share
# (Scripts/maclog.py), against logs made here: Python only, this Mac's log is not read, nothing is built.
#   Tests/checks/mac-log/run.sh             the shared part, then each reader's own --selftest
#   Tests/checks/mac-log/run.sh --mutants   one-place mutants of the three files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root/Scripts"
