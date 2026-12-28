#!/bin/bash
# The sweep's own rules (Scripts/harness-photos.sh --sweep): what it reads, plans, compares and calls wrong, on made-up
# screens and pictures. No simulator is looked at, booted or photographed, and no app is built.
#   Tests/checks/harness-sweep/run.sh             compile the picture tool and check
#   Tests/checks/harness-sweep/run.sh --mutants   one-place mutants of each file; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root" "$out"; exit; fi
swiftc -O Scripts/harness-photos/sweeppic.swift -o "$out/sweeppic"
python3 "$here/check.py" "$root" "$root/Scripts/harness-photos" "$out/sweeppic"
