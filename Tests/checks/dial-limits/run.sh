#!/bin/bash
# The limits of a dial at home (StreamClient.connect(to:)): none of them cuts off a connection that got through. Python alone: reads files, builds nothing.
#   Tests/checks/dial-limits/run.sh             the rules
#   Tests/checks/dial-limits/run.sh --mutants   each broken in a copy must be caught (a second)
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root"
