#!/bin/bash
# Every test harness and tool outside Tests/checks that compiles the apps' own files from a list kept by
# hand still builds (README.md): each one's real script runs in a scratch copy of the repository with
# stand-ins for the compiler (stand-in.py) that type-check what it is given and build nothing.
#   Tests/checks/harness-lists/run.sh [NAME ...]   all of them, or some (check.py's HARNESSES names them)
#   Tests/checks/harness-lists/run.sh --mutants    lists with a file missing, and the like; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
python3 "$here/check.py" "$root" "$out" "$@"
