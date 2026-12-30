#!/bin/bash
# A session that ended out of sight and its reconnect at the return (StreamClient.resumeHeldReconnect): which network it compares with. Python alone: reads files, builds nothing.
#   Tests/checks/held-reconnect/run.sh             the rules
#   Tests/checks/held-reconnect/run.sh --mutants   each broken in a copy must be caught (a second)
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root"
