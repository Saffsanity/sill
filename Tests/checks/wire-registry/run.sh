#!/bin/bash
# The wire's registry (registry.tsv, in this folder): ONE line for every kind number, every field of every message, every
# case of an enum a peer decodes, every generation number and every stored key, each with its owner, the release it first
# shipped in and what an older peer does with it. The source may have nothing of these that the registry has not, and the
# registry nothing the source lost: so a second taker of a number or a name, a field retyped or renamed, a required field
# added to a message that shipped, a new case without its gate and a stored key dropped all fail here, on the pull request
# that does it. Work not on main yet claims its lines first ("claimed"), as the list in StreamMessage.swift was for.
# Python only; reads files, writes nothing.
#   Tests/checks/wire-registry/run.sh             check the source against the registry
#   Tests/checks/wire-registry/run.sh --lines     the lines the source would need and the registry lacks, to paste and edit
#   Tests/checks/wire-registry/run.sh --mutants   one change each to the source or the registry; each must fail the check
# (check.py --samples makes the samples of Tests/checks/wire-floor from the same lines.)
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
if [ "${1:-}" = "--lines" ]; then python3 "$here/check.py" "$root" --lines; exit; fi
python3 "$here/check.py" "$root"
