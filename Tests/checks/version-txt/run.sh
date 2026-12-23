#!/bin/bash
# VersionTXT (Sources/StreamProtocol/VersionTXT.swift) on its own: the Mac's version of Sill in its Bonjour TXT record
# (`v`, #496) as a Mac says it and a device shows it beside its row's word ("Wi‑Fi · 0.7.1").
#   Tests/checks/version-txt/run.sh             compile and run the check
#   Tests/checks/version-txt/run.sh --mutants   one-line mutants of VersionTXT.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/StreamProtocol/VersionTXT.swift "$here/main.swift" -o "$out/check"
"$out/check"
