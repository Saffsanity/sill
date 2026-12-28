#!/bin/bash
# The Settings Tour (SettingsTourPolicy; Noah, 2026-12-28: "Everyone should get the settings tour offer, and it should be at the top
# next to the search bar … If someone skipped the setup, one extra card listing what they skipped"): main.swift, who is offered it and
# that it is offered once, its cards on every kind of device and Mac, what they light and that it is there, where the card stands,
# what the first-time setup remembers of the questions passed over, and every word; rules.py, the app's text and its tables: the offer
# in the list under the search field, nothing read or run before Settings opens, the names in the cards Settings' own in every language.
#   Tests/checks/settings-tour/run.sh             compile and run the check
#   Tests/checks/settings-tour/run.sh --mutants   one-line mutants of the files it reads; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
python3 "$here/rules.py" "$root/iOSClient"
python3 "$here/../module.py" "$name" "$root" "$out/check"
