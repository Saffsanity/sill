#!/bin/bash
# The pure checks split over CI's Macs: each check in exactly one shard, and one result that is green only when all of
# it passed (Tests/checks/shards.py, run-all.sh --shard, .github/workflows/ci.yml). Python and bash only: compiles
# nothing, runs no other check, reaches no network.
#   Tests/checks/check-shards/run.sh             run the check
#   Tests/checks/check-shards/run.sh --mutants   one-place mutants of those three files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root"
