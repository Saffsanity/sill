#!/bin/bash
# A check of nothing in Sill: what mutants-once/check.py runs both ways, copied into a folder of its own.
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
swiftc -Onone "$here/Toy.swift" "$here/main.swift" -o "$out/check"
"$out/check"
