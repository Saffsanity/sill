#!/bin/bash
# LaunchedApp (Sources/SillHost/LaunchedApp.swift) on its own: how long an app a device opened may take the picture once it shows
# a window, what ends that, and a window that shows while the picture is changing; the minutes a person sees, played through a
# stand-in for the coordinator; and that StreamCoordinator.swift, read as text, goes by it.
#   Tests/checks/launched-app/run.sh             compile and run the check
#   Tests/checks/launched-app/run.sh --mutants   one-line mutants of LaunchedApp.swift and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/LaunchedApp.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/StreamCoordinator.swift
