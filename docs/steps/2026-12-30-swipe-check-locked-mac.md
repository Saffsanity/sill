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
