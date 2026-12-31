#!/bin/bash
# The nightly speed record (Scripts/speed-record): its rules on tables and outputs made here, then run.py whole against
# standin.py, a stand-in host on 127.0.0.1. Python only: no SillHost, no encoder, nothing is built.
#   Tests/checks/speed-record/run.sh             both (about 25 s, nearly all of it the stand-in's)
#   Tests/checks/speed-record/run.sh --mutants   one-place mutants of record.py; each must fail the rules' part
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root/Scripts/speed-record"
alone   # a stand-in host on loopback, a second at a time
python3 "$here/whole.py" "$root" "$out"
