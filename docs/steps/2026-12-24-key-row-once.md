**One quick tap on an arrow, esc or tab of the key row is one press (2026-12-24, branch `key-row-once` from `test-build-071-fixes-4` at 5590de9a8; PR into the same).**

Noah, 2026-12-24, his iPhone Duo upright (iOS 27.3.1): "when Ctrl is locked on the toolbar and you press the arrow, it presses
many times (like the arrow is being held)". Refs #629.

- **What it was.** A console log of what each cap is told and sends (a try-only build) showed it was not a repeat: each quick tap
  sent its key twice. The Button's action came first, and HeldCap, knowing of no touch, sent the whole press; the press was told
  1 to 3 ms later (once 37 ms, where a spent latch had drawn the row again first), begun and ended at once, and HeldCap sent the key down and up
  again. With Control locked both are ⌃→, two Spaces a tap; with it only tapped the second is a bare →, which nobody notices; with
  nothing latched esc, tab or an arrow goes twice. A slow press in the same row was told in order, and once.
- **What tells the press late.** The row slides (`PhoneKeyStrip`), and a scroll view keeps a touch back until it knows it is no
  slide. A quick tap has lifted by then, so its press begins and ends in one moment, and SwiftUI calls the action before it draws
  the pressed state that `HeldCapStyle` listens to. This is read from the log and the code (quick taps late, slow ones not, in one
  row), not proven by a build without the scroll view: no tool here can put a finger on a SwiftUI button.
- **Since when.** `HeldCap` is from 2026-10-28 (#162, first in 0.6.0), whose row stood still. The sliding row is from #315
  (989686e89, 2026-11-05), first in 0.7.0; `HeldCap` is the same there, line for line, and on main. So by the code 0.7.0 and the
  0.7.1 builds from main have it on an iPhone with **Arrow Keys** on (off by default), for esc, tab and the four arrows; without
  that switch the row stands still. The fixes builds have it wherever the row slides: with Mic or Camera, or Function Keys, too,
  and in the halves' row. The full-rate work (#622) and #617 and #618 are not in 0.7.0 and are not needed for it.
- **The rule** (`HeldCap.latePress`, 0.15 s): a whole press sent by an action with no touch is noted, and the first press of the
  same cap told within 0.15 s is that tap's own and sends nothing, nor does its end. Four times the longest lateness seen; no other
  touch can be told so soon (a finger takes some 50 ms to lift and land, and the scroll view then holds it about 150 ms more), and
  if one were, its action would still send its one press. One late press for each action.
- **A quick tap on a second cap** while a finger holds the first lets the first up before its press, as a touch there does; before,
  the late press did that.
- **The others.** `ModifierHold` and `FunctionCaps` never had the fault: both act at the action or after a hold's timer, and a late
  press that ends at once stops its timer. Cases in both checks now say so. An F key for a Mac that takes only plain F keys goes
  through `HeldCap`, so it had it, and is fixed with it. No other key row has caps that are held.
- **Telling the press in time** was looked at and left: the scroll view's wait is what tells a slide from a press. Without it a
  slide that starts on an arrow would type the arrow. A held cap still goes down once the scroll view lets it.
- **`-SillKeyRowLog 1`** (DEBUG) keeps the console line for the next report (docs/BUILD-AND-RUN.md).
- **Verified**: `key-strokes` 734 checks and `function-keys` 63 on this branch; the log's own times are cases, and 2,000 random
  sessions of taps and holds told in either order make one press each. The iOS sources typecheck. Run by the branch's one heavy
  job (its log, not this file, has the result): both iOS builds, the mutants of `HeldCap` and `ModifierHold` (36, 10 of them new)
  and of `function-keys`, and run-all.
- **Untested, for Noah** (his Duo, a build of this branch): Control locked, one quick tap on → is one Space; Control tapped, one
  Space; nothing latched, one quick tap on → in a text field moves one character; → held repeats until the finger lifts.
