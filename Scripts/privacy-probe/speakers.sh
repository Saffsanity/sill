#!/bin/zsh
# TEST ONLY, NOAH ONLY. Run 9's speakers probe (PR #459, known defect 2 of PR #400): about 15 s, in Terminal.app, with
# Screen Recording for Terminal. A system sound plays in a loop; 4 s as it is, 4 s under a muted tap of every app's sound
# (macOS asks for System Audio Recording the first time), 4 s as it is again. It prints how loud ScreenCaptureKit heard
# it in each spell (whether a device would still get the sound while the speakers are silent) and you say whether the
# speakers went quiet in the middle spell. Never run by an agent: no agent makes an audio tap on this Mac.
# usage: Scripts/privacy-probe/speakers.sh [REPORT]   (default .build/privacy-probe/speakers-report.txt; appended to)
#        Scripts/privacy-probe/speakers.sh --build-only  (compiles, runs nothing; what an agent may run)
set -u
ROOT=${0:A:h:h:h}
HERE=${0:A:h}
OUT=$ROOT/.build/privacy-probe
mkdir -p $OUT
swiftc -O -o $OUT/speakers $HERE/speakers.swift || exit 1
if otool -L $OUT/speakers | grep -q VideoToolbox; then print -r -- "REFUSED: speakers links VideoToolbox"; exit 1; fi
if [[ ${1:-} == --build-only ]]; then print -r -- "Built $OUT/speakers; nothing run."; exit 0; fi
if [[ ! -t 0 || ! -t 1 ]]; then
  print -r -- "REFUSED: no terminal. This probe makes an audio tap and plays a sound: only Noah runs it, from Terminal.app."
  exit 2
fi
for p in Sill SillMenuBar SillHost; do
  if pgrep -x $p >/dev/null; then print -r -- "REFUSED: $p is running. Quit it first."; exit 2; fi
done
REPORT=${1:-$OUT/speakers-report.txt}
{ print -r -- "== speakers probe $(date '+%Y-%m-%d %H:%M:%S'), macOS $(sw_vers -productVersion)"; $OUT/speakers; } 2>&1 | tee -a $REPORT
print -n "Did the speakers go quiet in spell 2 only (y/n)? "; read answer; print -r -- "Noah: quiet in spell 2 only: $answer" >> $REPORT
print -r -- "Written to $REPORT"
