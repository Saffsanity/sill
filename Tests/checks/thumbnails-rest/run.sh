#!/bin/bash
# ThumbnailsRest (Sources/SillHost/ThumbnailsRest.swift): no thumbnails while every device's person has left Sill; random lives
# of up to four devices, and its use in WindowCatalog.swift and StreamCoordinator.swift, read as text.
#   Tests/checks/thumbnails-rest/run.sh             compile and run the check
#   Tests/checks/thumbnails-rest/run.sh --mutants   one-line mutants of the rule and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/ThumbnailsRest.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/WindowCatalog.swift Sources/SillHost/StreamCoordinator.swift
