**The Swipe to Type check holds on a Mac whose screen is locked (2026-12-30, branch `swipe-check-locked-mac` from main at 6861903).**

What: `SwipeRecorder` (a Debug build's alone) takes how its file is protected as a parameter, by default
`SwipeRecorder.protection`, complete protection as before. The check's own recorder takes none, and a case says the
default is complete protection. One mutant more: the default taken away.

Why: on 2026-12-30 every pure check ran by night on this Mac, twice, and swipe-typing failed both times, the same
two cases ("a line a swipe, its word only where it was said: 0", "from the landing, on the board: []"), on a clean
tree of main as well. Measured, not guessed: `ioreg` said the screen was locked (since 05:55), and a small Swift
program wrote a plain file, one under "until first unlock" and one under "unless open", and was refused one under
complete protection (NSCocoaErrorDomain 513 over POSIX 1). The recorder writes its first line under complete
protection, so on a locked Mac it wrote nothing and the check read no lines. GitHub's runners are never locked, so
it never showed there. While it failed, every mutant of swipe-typing would have been "caught" by those two lines
whatever it changed: no job of that night ran them.

Decisions: the device's protection stays what it was. The check does not try to read a file's protection back
(macOS answers nothing reliable there), it reads the constant. A mutant "the recorder writes as it likes, whatever
it was given" was written and taken out again: only a locked Mac catches it.

Verified on this Mac, its screen locked: the check holds (12146 checks); the new mutant and "the meant word lost"
are caught by their own cases. The whole mutant run and the app's build for the simulator: the owed board's job
`swipe-check-locked`.

Untested for Noah: nothing to try by hand. A Debug build on a device records swipes as before (not run on a device).

**What the lock had hidden (the same day).** With the check holding, its mutants ran truly for the first time on this
Mac at night: 94 of 98 caught. All four misses are main's, and each was looked at before anything was changed:
- "shift's letter is small": the landing's capital is on the Mac already, so the word comes out right whatever the
  swipe thinks it typed. The other choices are written new. A case: after shift, each of the three choices has its
  capital. Caught now.
- "how common is not counted": measured with the check's own hands (`run.sh --numbers`, 2056 swipes): without it the
  first guess is right 97.3, 89.4 and 77.3 % of the time against 98.0, 91.2 and 79.3 %. The check's numbers ("what was
  measured, less a few points") left room for that. A case that holds the two against each other: the usual hand at
  least 6 swipes more of 514 (it is 12), the sloppy one at least 2 (it is 5). Caught now.
- "the letters not looked for" (the part of a word's cost for its letters between the first and the last): taken out
  of the list. Without it: 97.8, 91.6 and 80.1 % at first against 98.0, 91.2 and 79.3 %, among three 100.0, 99.0 and
  93.9 % against 100.0, 99.3 and 94.0 %. No case can tell that apart honestly. Whether that part earns its place is a
  question for real swipes (the Debug recorder is there for it), not decided here: the code stays as it is.
- "in every build": taken out of the list. The case reads the recorder's file as text from the tree, and a mutant is
  compiled from a changed copy that the reading never sees; the case itself stands. A way to mutate what a check reads
  as text would be `Tests/checks/module.py`'s to give, for every check: not built here.
