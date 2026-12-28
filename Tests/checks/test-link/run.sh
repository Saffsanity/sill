#!/bin/bash
# TestLink (Sources/SillHost/TestLink.swift): the made-up slow, late and lossy link of a test host (SILL_TEST_LINK).
#   Tests/checks/test-link/run.sh             compile and run the check
#   Tests/checks/test-link/run.sh --mutants   one-line mutants of it and of its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
