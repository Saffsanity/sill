#!/bin/bash
# DiscoveryPolicy's waiting network browser (iOSClient/DiscoveryPolicy.swift) on its own: a browser left
# waiting in the foreground counts as failed after a few seconds, or at once when Sill becomes active, and
# the one made at the return from the background is made once more at that moment if it is not ready, with
# a model of `-SillBrowserWait` and the rows across it; the glue in StreamClient.swift read as text.
#   Tests/checks/browser-wait/run.sh             compile and run the check
#   Tests/checks/browser-wait/run.sh --mutants   one-line mutants of the rule and its glue; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O iOSClient/DiscoveryPolicy.swift "$here/main.swift" -o "$out/check"
"$out/check"
