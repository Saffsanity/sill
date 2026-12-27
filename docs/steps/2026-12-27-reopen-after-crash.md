**Sill for Mac opens itself again after a crash, once (2026-12-27, branch `reopen-after-crash` from main at e20a92c).**
On 2026-12-27 at 06:43 Sill for Mac crashed on Noah's Mac (the fault is #764's) and stayed closed until somebody opened it: it
opened itself again only when it was stuck. Asked whether it should after a crash too, once, not again within a minute, Noah: "Yes once and
not again".

**What it does.** A crash is SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE or SIGSYS: a bad address, a Swift trap, an abort,
an uncaught exception. Sill then opens itself again. A Sill opened this way that crashes before it has run a full minute stays closed
until a person opens it; after that minute a crash is a new one. Quit, an update, logout, SIGTERM and a force quit open nothing.

**How.**
- `CrashCatch`: a handler of those signals, set just before the app runs. It starts Sill's own program once, with a command made
  ready while Sill was well, and lets the crash go on: a fault happens again with no handler left, so macOS's report and its window are
  what they were. It allocates nothing and waits for no lock.
- `CrashReopen`: that short run (`Sill --after-crash …`, ended in main.swift before the app is made). It sleeps in the kernel until the
  crashed Sill is gone, asks `CrashReopenPolicy`, writes the record, runs `open` as a stuck Sill's reopening does
  (`DarkenPolicy.reopenCommand`), and ends. Its lines go to Sill.log.
- Nothing runs and nothing wakes until there is a crash: no process beside Sill, no timer. The minute is compared, not waited for.
- The next Sill reads the record once and deletes it, so a launch by a person is never taken for Sill's own.

**Why not macOS's launching service.** A launch agent (SMAppService) with KeepAlive for crashes would have to be what starts Sill, in place of the
login item and `open`: a new background item with macOS's own notice about it, a job that restarts every ten seconds for as long as
the crash comes back, and no way to say "once" or to keep out of an update's way. A process beside Sill that waits for its end is not told
by macOS how it ended unless it is Sill's parent, and would be there all the time.

**Beside what there was.**
- *A stuck Sill* (`Reopener.go`, `ReopenPolicy`; PrivacyWatchdog behind the black) keeps its rule and its count of 3 in an hour; a
  reopening after a crash does not count there. From the moment it opens the next Sill, a crash of the old one opens none.
- *An update that proves itself* (its first 30 s): the update's watcher puts the Sill before it back, so nothing else opens one.
- *Sill replaced while it ran* (an update, an install by hand): the file at its place is no longer the one that runs, so nothing starts.
- *Another Sill open by then* (macOS's window has a Reopen button): none is opened beside it.
- *The lock when the last device leaves*: handed over as a stuck Sill's is. The next Sill locks after 30 s unless a device is back. Until
  now a crash left the Mac unlocked.
- *`open -F`*: after crashes macOS may ask at a launch whether to reopen an app's windows, and until somebody at the Mac answers, no device
  would get in. Sill has no windows to bring back.
- *Off for a run*: `-SillReopenWhenStuck NO`, the stuck Sill's hidden default, turns off both. There is no switch in Settings for either.

**Its limits.**
- A thread other than the main one that runs out of stack: macOS ends the program without asking the handler, so Sill stays closed.
- A Sill that crashes a little more than a minute after each opening opens itself each time, without an end: every one is a first crash.
- A crash can't let go of the keys a device held or put back the windows Sill had sized, as before.

**Verified:** see the pull request. **Not verified:** a real crash of the real Sill.app (no agent crashes or starts it): macOS's report and window, the
time until Sill is back, a device that connects again. Noah's trial.
