#!/bin/bash
# SourceChange (Sources/SillHost/SourceChange.swift) on its own: the Mac's log line each time the streamed source
# changes (#532, for #346): what it was, what it became, and why; which reason a change is logged with. And a window that streams
# again for a device that connected as it was being stopped (2026-12-30), with StreamCoordinator.swift read as text for it.
#   Tests/checks/source-change/run.sh             compile and run the check
#   Tests/checks/source-change/run.sh --mutants   one-line mutants of SourceChange.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/SourceChange.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/StreamCoordinator.swift
