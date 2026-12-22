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
  too. It ends nothing by itself.
- `SessionLock` hears both of loginwindow's names (`LockPolicy.screenNames`).
- The feed's stream no longer refuses the Mac's idle sleep (`kCMIOHardwarePropertySleepingIsAllowed`; read in CoreMediaIO's
  code, not measured): it runs whenever the switch is on.
- Two waits on helper programs got an end: `system_profiler` (killed 2 s after it ignores being stopped) and `pmset
  displaysleepnow` (10 s), which held the queue where the next lock waits.

**Decisions**
- The feed stops at the console's own sign, not at a lock: a lock moves no camera, and the two switches in the log give the
  same 0.9 s. Sill Camera is unchanged (its notice follows the reply already; CoreMediaIO's own does the same).
- The watch only says. Ending and reopening a hung Sill, as PrivacyWatchdog does while the screen is black, is Noah's to decide.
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
