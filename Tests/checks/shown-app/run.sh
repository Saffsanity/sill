#!/bin/bash
# The app a window is listed under on a device (Noah, 2026-12-25: Steam's windows were "Steam Helper", with no icon): ShownApp,
# which process is a helper of which app, which processes are asked for an app's windows, which copy of an app is opened again;
# and, read from the repository, that the list, its icons and the picks of an app go by it.
# Compiled with the files in module.txt as one module.
#   Tests/checks/shown-app/run.sh             compile and run the check
#   Tests/checks/shown-app/run.sh --mutants   one-line mutants of ShownApp.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
