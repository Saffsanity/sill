#!/bin/bash
# The watch on Sill's main queue (MainWatchPolicy, MainWatch; docs/steps/2026-12-21-fix-host-stall.md): when a hang is said
# and when not (a Mac asleep, a process that did not run), what the line says Sill was doing there, the walk up a stopped
# thread's frames, and this process's own main thread held for real while another thread reads its calls; then the wiring of
# the 2026-12-21 fix, read as text: every CoreMediaIO call of Sill.app's sink bounded, the feed stopped by the console's
# witness before anything else of a look, the unlock's own notice, the watch started with the host.
# And when a stuck Sill opens itself again (ReopenPolicy, Reopener; 2026-12-22): its time, its bound, what holds it, its lines.
#   Tests/checks/main-watch/run.sh             compile and run the check
#   Tests/checks/main-watch/run.sh --mutants   one-line mutants of the policy, the walk and the wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
alone   # a main thread held for a time, and what is said of it when
"$out/check" "$root"
