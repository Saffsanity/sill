#!/bin/bash
# AppsList (iOSClient/AppsList.swift), with the wire's AppInfo and AppDates: the Apps list's sections, its sort, this device's
# favorites on each Mac, and the words of its menu (Noah, 2026-12-23). The dates the Mac sends: Tests/checks/app-dates.
#   Tests/checks/apps-list/run.sh             compile and run the check
#   Tests/checks/apps-list/run.sh --mutants   one-line mutants of AppsList.swift and AppDates.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
