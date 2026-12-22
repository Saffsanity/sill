#!/bin/bash
# The Mac's own Ethernet before its Wi-Fi (Noah, 2026-12-22: "Sill should prefer Ethernet by itself … USB > Ethernet > Wi-Fi >
# Direct > VPN"), both ends: what a Mac says (EthernetOffer), how it says it to its paired devices alone (EthernetTXT, the
# Bonjour record's `e`), and what a device makes of it (DiscoveryPolicy, "The Mac's Ethernet" and pathPlan), with the plan as
# it was before as the oracle for every Mac that says nothing, and a model of docks, pulls, lost words and networks that
# cannot reach it. Compiled with the files in module.txt as one module (../module.py drops their `import StreamProtocol`).
#   Tests/checks/mac-ethernet/run.sh             compile and run the check
#   Tests/checks/mac-ethernet/run.sh --mutants   one-line mutants of the three; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
