#!/bin/bash
# The Tip Jar (iOSClient/TipJar.swift; docs/tip-jar-plan.md): which amounts, what a typed one finds, "Are You Sure?" before any
# purchase, what each outcome shows, the row hidden without products, the words; and, from the sources, that a tip unlocks
# nothing, one place buys, and the local StoreKit file holds the first products.
#   Tests/checks/tip-jar/run.sh             compile and run the check
#   Tests/checks/tip-jar/run.sh --mutants   one-line mutants of the Tip Jar's files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/TipJar.swift "$here/main.swift" -o "$out/check"
"$out/check" .
