#!/bin/bash
# Nothing a person reads is left out of the String Catalogs, no translation breaks its sentence, and the log, the wire and
# the English itself stay as they are. Python and Xcode's xcstringstool; reads files, builds nothing.
#   Tests/checks/localization/run.sh                 the rules, and how much each language still lacks
#   Tests/checks/localization/run.sh --missing ja    and which sentences those are
#   Tests/checks/localization/run.sh --mutants       each rule broken once must be caught (about three minutes)
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = --mutants ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root" "$@"
