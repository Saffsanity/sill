#!/bin/bash
# The Sill Folder (docs/files-sync-plan.md): the wire's sync ops and fields, additive; SyncNames on hostile names; the
# index; SyncPlanner case by case and on 20,000 random three-way states applied through a model of both folders;
# SyncPolicy; the words; SyncDisk and FileStore.finishSync on a scratch folder of its own under .build/checks/folder-sync.
# Compiled with the files in module.txt as one module.
#   Tests/checks/folder-sync/run.sh             compile and run the check
#   Tests/checks/folder-sync/run.sh --mutants   one-line mutants of SyncPlanner.swift, SyncDisk.swift and the wire; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
