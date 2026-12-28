#!/bin/bash
# FilterSigns (Sources/SillHost/FilterSigns.swift) on its own: what macOS's own log of this process says of its network
# filter when devices' connections stall (issue #314): which lines tell a failure, how they are counted, Sill.log's line;
# and, read as text (under the folder SILL_CHECK_ROOT names, for the mutants; the repository otherwise), that FilterLog.swift
# reads this process's entries alone and lets no line of them out, and that Door.swift asks once a run, off its queue.
# Its `package` access needs -package-name.
#   Tests/checks/filter-signs/run.sh             compile and run the check
#   Tests/checks/filter-signs/run.sh --mutants   one-line mutants of the rule and its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/FilterSigns.swift "$here/main.swift" -o "$out/check"
"$out/check"
