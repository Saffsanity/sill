#!/bin/bash
# The lock on a Mac with no screen, and the way back in (Noah, 2026-12-08; docs/privacy-mode-plan.md, rule 10): Sill locks
# a Mac whose only display is Sill's when the last device leaves, and a device that comes back always gets in again. A Mac
# modelled around the real rules (PrivacyPolicy, HeadlessDesktopPolicy, LockPolicy, DisplayWake, DisplayMakeGuard): a Mac
# mini with no monitor by hand, 4,000 random lives with three ways back in for each lock, and the wiring read as text. Compiled as one
# module (module.txt; ../module.py drops their `import StreamProtocol`); nothing here makes a display or locks anything.
#   Tests/checks/screenless-lock/run.sh             compile and run the check
#   Tests/checks/screenless-lock/run.sh --mutants   one-line mutants of those rules and of their wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
