#!/bin/bash
# WindowNews (Sources/SillHost/WindowNews.swift): the catalog looks at the windows soon after a click or a key changed one; random
# runs of its loop in made-up time, and its use in WindowCatalog.swift and StreamCoordinator.swift, read as text.
#   Tests/checks/window-news/run.sh             compile and run the check
#   Tests/checks/window-news/run.sh --mutants   one-line mutants of the rule and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/WindowNews.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/WindowCatalog.swift Sources/SillHost/StreamCoordinator.swift
