#!/bin/zsh
# TEST ONLY. Run 9's probe (PR #459, the darkening's known defects 4 and 5): two answers only a real Mac gives, for Noah
# to run himself in Terminal.app, about 3 minutes. Never run by an agent (no agent posts input or darkens a screen here).
#   1. keys (about a minute; nothing goes dark): a window with a field and a password field. You type five letters in
#      each; the probe reads the window server's count of key downs and says whether it rose while the password field
#      had the keyboard (secure input on). Then it types five letters into its own first field, as Sill posts a device's
#      keys, and says whether those were counted too. Sill's run 9 notices a key at the dark Mac under secure input from
#      that count (DarkenPolicy.hiddenKey); it never prints which key.
#   2. plug (about a minute; every screen black for at most 40 s, under a hard 42 s kill from this shell): plug a monitor
#      in (or connect Sidecar) while black, and say how long its picture showed before it turned black; the probe says
#      how long after macOS's reconfiguration callback its black window was made and listed on screen.
# usage: Scripts/privacy-probe/run9.sh [REPORT]      (default .build/privacy-probe/run9-report.txt; appended to)
#        Scripts/privacy-probe/run9.sh --build-only  (compiles, runs nothing; what an agent may run)
# Refused without a terminal and while Sill, the bare SillMenuBar or a SillHost runs. Needs Accessibility for Terminal
# (step 1's own five key presses), as G0 did. Ctrl-C ends it at any time, the screens back at once.
set -u
ROOT=${0:A:h:h:h}
HERE=${0:A:h}
OUT=$ROOT/.build/privacy-probe
mkdir -p $OUT
swiftc -O $HERE/run9.swift -o $OUT/run9 || exit 1
if otool -L $OUT/run9 | grep -q VideoToolbox; then print -r -- "REFUSED: run9 links VideoToolbox"; exit 1; fi
if [[ ${1:-} == --build-only ]]; then print -r -- "Built $OUT/run9; nothing run."; exit 0; fi
if [[ ! -t 0 || ! -t 1 ]]; then
  print -r -- "REFUSED: no terminal. This probe posts five key presses into its own window and darkens the screens: only Noah runs it, from Terminal.app."
  exit 2
fi
for p in Sill SillMenuBar SillHost; do
  if pgrep -x $p >/dev/null; then print -r -- "REFUSED: $p is running. Quit it first: the probe runs on a Mac at rest."; exit 2; fi
done
REPORT=${1:-$OUT/run9-report.txt}
mkdir -p ${REPORT:h}
exec > >(tee -a $REPORT) 2>&1
print -r -- "=== Sill run 9 probe, $(date), $(sw_vers -productVersion), $(sysctl -n hw.model)"
ask() { print -r -- "$1"; local a; read -r a; print -r -- "ANSWER: $a" }
print -r -- "--- 1. keys: nothing goes dark. A window opens; follow its three lines (about 40 s)."
$OUT/run9 keys 40
ask "Did the window take your letters in both fields? (yes / no)"
print -r -- "--- 2. plug: every screen goes black for at most 40 s. Have a monitor's cable (or Sidecar) ready; press Return to start."
read -r _
( sleep 42; pkill -9 -x run9 ) &
GUARD=$!
$OUT/run9 plug 40
kill $GUARD 2>/dev/null
ask "Did the new screen show its picture before it turned black? If so, about how long (a flash, half a second, a second or more)?"
print -r -- "=== done. The report: $REPORT"
