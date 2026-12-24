#!/bin/bash
# SyncNotices (Sources/StreamProtocol/SyncNotices.swift; docs/files-sync-plan.md §12) on its own: what a round of the Sill
# Folder did as events, the words for a burst of them, and which notice shows when (the board, driven by a clock of the
# check's own, 3,000 random sessions among them).
#   Tests/checks/sync-notices/run.sh             compile and run the check
#   Tests/checks/sync-notices/run.sh --mutants   one-line mutants of SyncNotices.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
