#!/bin/bash
# Nothing of Sill for Mac ships with a part missing: Scripts/release.sh's refusals (missing_parts, require_parts and
# parts_preflight_problems) and the workflows' SILL_CAMERA_EXTENSION. Run on stand-in bundles of a one-line program,
# signed ad hoc in a folder of their own; nothing of Sill is built, installed or run, and nothing reaches Apple or GitHub.
#   Tests/checks/release-parts/run.sh             run the check
#   Tests/checks/release-parts/run.sh --mutants   one-place mutants of release.sh and the workflows; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root"
