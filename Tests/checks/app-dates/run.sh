#!/bin/bash
# AppDatesReader and AppUseRecord (Sources/SillHost/AppDatesReader.swift): when the Mac's apps were last used and updated, for
# a device's Apps list (kind 63), on made-up apps in the check's own folder; and what Sill for Mac keeps of the apps in front.
#   Tests/checks/app-dates/run.sh             compile and run the check
#   Tests/checks/app-dates/run.sh --mutants   one-line mutants of AppDatesReader.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
