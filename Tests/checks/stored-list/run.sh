#!/bin/bash
# The lists this device keeps, with several of Sill's windows open (StoredList, iOSClient): what one window stores, no
# other window's write takes away, for the saved Macs, their groups, names and favorites and the Macs with Direct
# Wireless; 2,000 random lives of up to four windows against one plain list; and the app's own use of it, read as text.
#   Tests/checks/stored-list/run.sh             compile and run the check
#   Tests/checks/stored-list/run.sh --mutants   mutants of StoredList.swift and of the app's use of it; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
