**Sill for Mac opens itself again after a crash, once (2026-12-27, branch `reopen-after-crash` from main at e20a92c).**
On 2026-12-27 at 06:43 Sill for Mac crashed on Noah's Mac (the fault is #764's) and stayed closed until somebody opened it: it
opened itself again only when it was stuck. Asked whether it should after a crash too, once, not again within a minute, Noah: "Yes once and
not again".

**What it does.** A crash is SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE or SIGSYS: a bad address, a Swift trap, an abort,
an uncaught exception. Sill then opens itself again. A Sill opened this way that crashes before it has run a full minute stays closed
until a person opens it; after that minute a crash is a new one. It never opens itself more than three times in an hour, stuck and
crashed counted together: the fourth crash in an hour leaves it closed, and the log says why. Quit, an update, logout, SIGTERM and a force quit open nothing.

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

**Three in an hour** (the main session's default, 2026-12-27; Noah may overrule it). Without a bound, a Sill that crashes a little more
than a minute after each opening would open itself without an end, for every one is a first crash. The bound is the stuck Sill's own
(`ReopenPolicy.most` in `within`), and so is the count: the file `reopenings` in Application Support/Sill, with a third word, `crash`,
beside `stuck` and `dark`. Why that file and not one more: it was already on the disk before Sill ends, bounded, and proof against a clock
set back; one file is the only way for the two to count together; and a Sill from before this change skips a line it does not know, so
going back to one is safe. `ReopenCount` reads and writes it for both. The record of the one launch (`opened-after-crash`) stays apart:
it is read once and deleted, and the count must last the hour. A person's opening does not start the count afresh, nor does it for a stuck Sill.

**Beside what there was.**
- *A stuck Sill* (`Reopener.go`, `ReopenPolicy`) keeps its rule; a crash's reopenings now count towards its three in an hour. From the
  moment it opens the next Sill, a crash of the old one opens none.
- *A Sill stuck behind the black* (PrivacyWatchdog) keeps its rule too: once in ten minutes, whatever the count says, as before. Its
  reopenings count for the other two.
- *An update that proves itself* (its first 30 s): the update's watcher puts the Sill before it back, so nothing else opens one.
- *Sill replaced while it ran* (an update, an install by hand): the file at its place is no longer the one that runs, so nothing starts.
- *Another Sill open by then* (macOS's window has a Reopen button): none is opened beside it.
- *The lock when the last device leaves*: handed over as a stuck Sill's is. The next Sill locks after 30 s unless a device is back. Until
  now a crash left the Mac unlocked.
- *`open -F`*: after crashes macOS may ask at a launch whether to reopen an app's windows, and until somebody at the Mac answers, no device
  would get in. Sill has no windows to bring back.
- *Off for a run*: `-SillReopenWhenStuck NO`, the stuck Sill's hidden default, turns off both. There is no switch in Settings for either.

**Its limits.**
- A thread other than the main one that runs out of stack: macOS ends the program without asking the handler, so Sill stays closed. Looked
  at again and left. Such a thread needs a second stack of its own, and the one way to give it to every thread, those of the queues too
  (`pthread_introspection_hook_install`), is one Apple's header says not to rely on in an app that ships. The other way, a thread that
  receives macOS's own message about the fault (a Mach exception port), would stand between every bad address and macOS's report, and
  only a real crash of the real Sill could show that the report still comes.
- The three in an hour count from the disk, so after three reopenings Sill also stays closed (or stuck) for a new fault until the first is an hour old.
- A crash can't let go of the keys a device held or put back the windows Sill had sized, as before.

**Verified:** `crash-reopen` 4,164 checks and its 87 mutants, `main-watch` 337 and its 129, the checks around them, the release build (the pull request has the
list). **Not verified:** a real crash of the real Sill.app (no agent crashes or starts it): macOS's report and window, the
time until Sill is back, a device that connects again. Noah's trial.
