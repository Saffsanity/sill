#!/bin/bash
# Word Suggestions on Laptop Keyboard (iOSClient/TapSuggestions.swift): when three words show for the letters tapped, which ones,
# what a tap on one sends, what forgets the letters; and the wiring as text.
#   Tests/checks/tap-suggestions/run.sh             compile and run the check
#   Tests/checks/tap-suggestions/run.sh --mutants   one-line mutants of the file; each must fail it
#   Tests/checks/tap-suggestions/run.sh --numbers [LIST]   how soon the right word is among the three, and how often a slip is
#                                                   mended, with the check's words or a list of yours (a word, a tab, how often)
here="$(cd "$(dirname "$0")" && pwd)"
list="${2:-}"; [ -f "$list" ] && list="$(cd "$(dirname "$list")" && pwd)/$(basename "$list")"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check" || exit
[ "${1:-}" = "--numbers" ] || exit 0
"$out/check" --numbers ${list:+"$list"}
