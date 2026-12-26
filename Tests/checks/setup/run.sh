#!/bin/bash
# The first-time setup of Sill for iPhone and iPad (Noah, 2026-12-26; docs/first-run-setup-plan.md): main.swift, who sees it, its
# pages, what each button stores and where it goes, every word, and where the page goes on every screen (SetupPolicy,
# SetupCopy, SetupLayout, with the settings they set, compiled as one module); rules.py, the app's text: the decision before
# anything of Sill's is stored, the search held until the setup lets go, the camera's page asked for as Settings asks, each
# choice in its setting's own place, nothing that moves for ever.
#   Tests/checks/setup/run.sh             compile and run the check
#   Tests/checks/setup/run.sh --mutants   one-line mutants of the files it reads; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
python3 "$here/rules.py" "$root/iOSClient"
python3 "$here/../module.py" "$name" "$root" "$out/check"
