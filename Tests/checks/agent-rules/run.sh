#!/bin/bash
# The AI agents' rules, tools and protocol (docs/mcp-plan.md, issue #479), pure: README.md says what is checked.
#   Tests/checks/agent-rules/run.sh             compile and run the check
#   Tests/checks/agent-rules/run.sh --mutants   one-place mutants of the sources; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
