#!/bin/bash
# Sill for Mac opens itself again after a crash, once (CrashReopenPolicy, CrashCatch, CrashReopen;
# docs/steps/2026-12-27-reopen-after-crash.md): the rules, then the handler and the short run after it for real, in processes
# of this check's own that end by themselves (nothing crashes for macOS, so no report and no window), then the wiring as text.
#   Tests/checks/crash-reopen/run.sh             compile and run the check
#   Tests/checks/crash-reopen/run.sh --mutants   one-line mutants of the three files and the wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
SILL_CHECK_ROOT="$root" python3 "$here/../module.py" "$name" "$root" "$out/check"
