#!/bin/bash
# FinderKeys (Sources/SillHost/FinderKeys.swift) on its own: which shortcut of a device is meant for Finder, after its key row opened
# Finder for it; the keys as the device sends them (iOSClient/KeyRowKeys.swift, read as text); and that StreamCoordinator.swift, read
# as text, brings Finder forward before it presses one, and presses it nowhere else.
#   Tests/checks/finder-keys/run.sh             compile and run the check
#   Tests/checks/finder-keys/run.sh --mutants   one-line mutants of FinderKeys.swift and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/FinderKeys.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/StreamCoordinator.swift iOSClient/KeyRowKeys.swift
