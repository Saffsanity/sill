#!/bin/bash
# Swipe to Type on Laptop Keyboard (iOSClient/SwipeWords.swift, SwipeMatcher.swift, SwipeToType.swift, SwipeRecorder.swift): which
# word a finger's way over the keys is, what is a swipe and what a slip, what goes to the Mac; and the wiring as text.
#   Tests/checks/swipe-typing/run.sh             compile and run the check
#   Tests/checks/swipe-typing/run.sh --mutants   one-line mutants of the files; each must fail it
#   Tests/checks/swipe-typing/run.sh --numbers [LIST]        how often the right word comes first or among three, with the
#                                                check's own words or a list of yours (a word, a tab, how often, a line each)
#   Tests/checks/swipe-typing/run.sh --recording FILE LIST   the same for a person's swipes (SwipeRecordings.jsonl, a Debug build's)
here="$(cd "$(dirname "$0")" && pwd)"
args=("$@")
for n in "${!args[@]}"; do [ -f "${args[$n]}" ] && args[$n]="$(cd "$(dirname "${args[$n]}")" && pwd)/$(basename "${args[$n]}")"; done
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check" || exit
[ "${1:-}" = "--numbers" ] || [ "${1:-}" = "--recording" ] || exit 0
"$out/check" "${args[@]}"
