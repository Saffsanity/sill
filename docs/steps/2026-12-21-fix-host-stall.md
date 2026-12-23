**Sill for Mac hung after a user switch, with the camera's switch on (2026-12-21, branch `fix-host-stall` on `camera` at 99dd930, draft #401).** Noah, 2026-12-21: "Sill wont connect to my Duo, even wired". Stacks on `camera`: the cause is the camera's feed; the watch and the lock's part need nothing of it.

**What happened** (Sill 0.7.1 (2721), macOS 27.3, read from macOS's own log of the process and from CoreMediaIO's code; no
debugger, nothing attached). docs/camera-plan.md §22 has the lines and the mechanism:
- 14:16:41.830: another user logs in; CoreMediaIO, inside Sill, suspends the cameras on a queue of its own and hangs there,
  holding the lock of Sill Camera's device, because Sill keeps a stream to Sill Camera running all day. Nothing shows: the main
  thread, the network, the status line and the lock's queue go on for three hours.
- 17:14:56.798: this account back on the screen; CoreMediaIO's own work on Sill's main thread takes that lock and never
  returns. The status line, the lists devices wait for after their hello, the menu: all of it is the main thread's.
- No "Unlocked" line, though the screen was unlocked at 17:15:43.940 and SessionLock's queue ran: loginwindow posts an unlock
  under `com.apple.sessionagent.screenIsUnlocked`, and Sill heard only `…screenIsLocked` there; the unlock came to it through
  Sill.app's main thread or the once-a-second look that the main thread starts.
- The lock lines of that morning (08:04 to 08:26) were no locks: each is a start of Sill on a locked Mac (test builds going in),
  which is also why start-up lines follow each. This process met its first change of the screen at 14:16:40.
- Not the cause, by the same log: the wake at 17:14:08, the network change at 17:14:31 and Bonjour's registering (done by
  17:14:37), the lid, the darkening, the displays (the main thread's own work for the lock ended at 17:14:56.630).

**What changed**
- `CameraSink` feeds Sill Camera only while this account is on the Mac's screen (`SessionLock.onScreen`, `accountOnScreen`,
  `CameraSinkPolicy.Screen`): the stream is stopped by Sill about 0.9 s before CoreMediaIO suspends, so it has nothing to wait
  for; again 3 s after the return, never while CoreMediaIO still counts the account as switched away.
- Every CoreMediaIO call of the sink has a name and 5 s (`call`, `CameraSinkPolicy.Calls`): past them one line, Settings says
  Sill Camera isn't answering, nothing piles up behind it, and its return is said. A question 4 s after each leaving shows a
  hang of CoreMediaIO's before the return would.
- `MainWatch` and `MainWatchPolicy`: a queue of its own asks the main queue to answer every 20 s; 60 s without one is said once,
  with what Sill noted it was doing (`MainWork.began` at the start of the lock's, the displays', the wake's, a device's
  arrival's and message's and a source switch's work, and at making or removing a display, the keychain, Launch at Login, the
  permissions, a device's clipboard) and, in Sill.app, the main thread's calls (`MainStack`). PrivacyWatchdog's end says them
  too. (It ended nothing by itself until 2026-12-22: below.)
- `SessionLock` hears both of loginwindow's names (`LockPolicy.screenNames`).
- The feed's stream no longer refuses the Mac's idle sleep (`kCMIOHardwarePropertySleepingIsAllowed`; read in CoreMediaIO's
  code, not measured): it runs whenever the switch is on.
- Two waits on helper programs got an end: `system_profiler` (killed 2 s after it ignores being stopped) and `pmset
  displaysleepnow` (10 s), which held the queue where the next lock waits.

**Decisions**
- The feed stops at the console's own sign, not at a lock: a lock moves no camera, and the two switches in the log give the
  same 0.9 s. Sill Camera is unchanged (its notice follows the reply already; CoreMediaIO's own does the same).
- The watch only said until Noah decided, 2026-12-22: below.
- A process of its own for the feed would keep CoreMediaIO off Sill's main thread altogether: Noah's to decide, later.

**Verified** (the latest numbers of the loopback gates and of main-watch's mutants are in the pull request, #580)
- CI on da04e28f: the release build, every pure check, the iOS app for the simulator, the CLI's exits.
- `main-watch` (new; its mutants found one gap in the check itself, closed), `camera-app` (4,622 cases, all 118 mutants caught),
  `lock-policy` (1,714 cases; the 12 mutants of LockGate and the two names caught, every other pattern still found),
  `sill-displays` (65), `repo-rules` (13).
- `Scripts/stall-check/live.py`: the symptom of 2026-12-21 on a synthetic host on loopback (the main queue held for 8 s: the
  hello logged, no list, no status line; the watch says it, and in the bare SillMenuBar binary shows the 24 calls the main
  thread is in), the feed's words through a user switch (its dry run), and loginwindow's unlock heard while the main queue is held.
- Merged into the 0.7.1 test tree (`test-build-071` at 2eb97483) without a conflict: it builds, and the changed checks pass there.

**Not verified, for Noah** (docs/camera-plan.md §13.5, 26; it needs the signed Sill, Sill Camera and two accounts): a real user
switch with the feed running; the Mac's idle sleep with the feed running.

**Sill opens itself again when it is stuck** (Noah, 2026-12-22, asked "Should Sill reopen itself when stuck for 60 seconds? Today it
only logs.": "Yes"). In every state, once the watch has said that the main thread has not answered for 60 s and in what it is
stuck, Sill.app starts itself again and ends, the way PrivacyWatchdog does behind the black after 10 s (`Reopener`, one code for
both); the rules are `ReopenPolicy`'s. What each case came to:
- *A loop*: 3 reopenings in an hour at most, the black's counted too, kept in ~/Library/Application Support/Sill/reopenings and
  read back before anything ends. The fourth hang in an hour is said, with the bound, and that Sill stays as it is, also once
  the hour is over: nobody is there to see a Mac that reopens Sill all night. With no count written, nothing ends.
- *Sleep*: the 60 s run on a clock that stops while the Mac sleeps, start afresh at every wake (the other clock's jump shows it),
  and a gap in which Sill itself did not run counts as one tick. A Mac that wakes for moments never gets there.
- *A question on the Mac's screen*: Sill.app runs no modal loop (the check reads for one); its Open panel is `begin`, its errors
  are inline, its menus turn the main loop, which answers the watch. Should a loop ever run from within the main queue,
  the watch sees it turn (asked through the run loop beside the queue) and holds. Calls that macOS answers only once a
  person did hold it too, each marked (`mayAsk`): the two permission alerts, and the keychain's four where it is the
  login keychain (a build of one's own; Sill.app's is the data-protection keychain, which asks nobody). Looked at again every 20 s.
- *An update proving itself* (its first 30 s): held; its watcher takes a Sill that ends then for a broken one and puts the copy
  before it back.
- *What a stuck Sill holds when it ends*: the black, the hidden pointer, Sill's displays, the camera's feed and the sound go with
  the process (macOS moves the windows of a display that goes; the window on Sill's own is put home first, VirtualStage's
  way at every end). A device's held keys and buttons are let go and the windows Sill sized put back from what the main actor
  noted last (`LeftBehind`, 3 s at most). A file under way is lost and its partial file deleted before the next transfer, as
  after a crash. A recording is the device's own: what it has by then is its video. Sill Camera shows its own picture until
  the new Sill feeds it. No goodbye reaches the devices: they see the connection end and dial again.
- *The lock when the last device leaves* was silently skipped by such an end, also the black's: the file carries that it was owed,
  and the next Sill takes the visit over as a dropped connection's (`PrivacyPolicy.State.takeOver`): it locks after 30 s
  unless a device is back.
- *A locked Mac*: nothing to do; the starts of 2026-12-21's morning were on a locked Mac and read its lock from the first look.
- *The log*: its lines are in the file before the count is written; `open` has 5 s to say that macOS could not start Sill, and
  then this one stays. If the main thread answers while the log is written, nothing ends.
- Off for a run: `-SillReopenWhenStuck NO`, no switch in Settings. The CLI and the bare binary never reopen themselves (a test
  host does with SILL_TEST_REOPEN).

**Verified, the reopening** (2026-12-22; the latest numbers are in the pull request, #580)
- `Scripts/stall-check/live.py` on 02bdaae6, loopback: a host stuck for good says so, starts itself again 0.10 s later and the new
  one answers a device's hello; three times, then the fourth stays and says why; the lock the first one owed is taken over at the
  second's start and called off by the device that is back; in the bare SillMenuBar binary the hang, its calls and the
  reopening are in the log's file before the process ends; turned off, it only says. Two of its 45 verdicts failed, both the
  gate's own fault: it took a process that had ended, not yet waited for, for a running one, and looked for the
  word "dropped" where a wait that is 30 s already has the plain line.
- `main-watch`'s mutants found two gaps, closed: nothing made sure that no line of a reopening comes before the hang's own, nor
  that an answer starts the reopening's time afresh. The second is read as text, so every mutant now also runs over a copy of
  the files with its change in it. `privacy`'s found a second look at the switch in `takeOver` that did nothing; it is gone.
- Merged into `test-build-071` at 2eb97483 in a throwaway copy: no conflict, it builds, both checks pass there.

**Not verified, the reopening**: a real stuck Sill.app, `open` starting it (also with another account on the screen), and keys let
go or windows put back on a real Mac. A Mac whose lock is owed when Sill reaches the bound does not lock: that Sill is stuck.
