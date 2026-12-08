**Privacy, run 9: the darkening's 14 known defects (PR #400), each fixed, reduced, or explained (2026-11-29, branch `privacy-darken-fixes` from `privacy-darken` at 481a129e; draft PR #459, which sits on #400).**

Noah, 2026-11-29, after reading #400's list of known defects: "Deploy an agent to fix the 14 known defects in the
meantime". #400 itself is untouched (he may merge it as it is); this branch is made from its head and merges main in
when #400 lands. The darkening's own notes: docs/steps/2026-11-18-privacy-darken.md (runs 1 to 8).

- **The verdicts, decided from the code and the system before building** (sill-handoff's next/darken-fixes/VERDICTS.md
  has each one's evidence):
  1. A dropped connection showed the desktop after 5 s: **fixed** (host only). 2. The Mac's speakers keep playing:
  **Noah's** (a new macOS permission). 3. #402's lock locked a Mac unlocked at the desk: **fixed**. 4. A display
  plugged in while dark: **stays** (macOS's own order; a probe step measures it). 5. A key under secure input went
  unnoticed: **reduced** (noticed; it still reaches the field). 6. The key or click that locks reached the app:
  **reduced** (a click while no device is connected is taken by the black). 7. The black lifted 2 s after an unlock:
  **fixed**. 8. Sill's own windows under the black: **Noah's** (a safety choice; kept). 9. A window above 1501: **stays**
  (a limit of the window levels). 10. The watchdog's quit: **Noah's** (a safety choice; kept). 11. A Touch Bar: **stays**.
  12. VoiceOver read the covered windows: **fixed**. 13. The pointer up to a second on the black: **reduced** (a tenth).
  14. A one-frame flash at a renewal: **stays**.
- **Defect 1, a dropped connection keeps the 30 s cover.** What the Mac can tell, read in StreamServer and measured on
  loopback: the Mac itself drops a device it stopped hearing (away from home, "Client silent for N s, dropping" after
  8 s; at home, "Client not draining for 4 s, dropping"), TCP's keepalive ends one that went quiet, and a device that
  ends its own session (Disconnect, Sill closed on it, Picture in Picture ending in the background) does it while it
  still pings four times a second (StreamClient.pingInterval, 0.25 s) and reads. How the connection ends says nothing: a
  plain close with frames still unread is a reset on macOS (a loopback experiment here: "Connection reset by peer" for a
  close with unread data and for SO_LINGER 0; an end of stream only after reading everything), so a Disconnect reaches
  the Mac as a reset, as a crash does. Noah's own Sill.log (read only) agrees: every departure of his trials came 70 to
  170 ms after "Keyframe for …: its picture was interrupted." (Disconnect's fresh-picture ask) with no drop line, and
  the one drop that day said "Client not draining for 4 s, dropping". So StreamServer now records, for each session it
  forgets (`unregister`), who closed it (`Departure.byMac`: `.silent`, `.stalled`, `.cutOff` for the Mac's own user's
  Remove, Require pairing or Remote Access, or a broken message; nil for the device or the network), how long ago the
  device was last heard, and how long the Mac's sends to it had been stuck (`lastProgressAt`, stamped at each send taken
  and at a send queued with nothing waiting; a send that failed at the end is no progress, `sendFailed`, so a link
  stuck before a reset still reads stuck). DarkenPolicy.dropped: the Mac's own drop is a drop, its user's cut a leave,
  and otherwise a leave only when the device was heard within `leftWithin` (2 s, eight of its pings) and its link was
  not stuck that long (a device ends its session for silence, its liveness check, only when the Mac's sends stopped
  reaching it). A drop's wait is `dropWait`, the lock's own 30 s (a test host's SILL_TEST_PRIVACY_GRACE shortens it as
  the lock's), with its own line ("the last device's connection dropped; … 30 s"), when Settings' Stay dark 30 seconds
  if a connection drops is on (`HostConfig.darkenCoversDrops`, on; shown under the wait while it is 5 seconds). A leave
  keeps Settings' 5 s. The coordinator hands each departure's record to the darkening (`onClientDisconnected` now
  carries it). Not built: a goodbye from the device (a new kind older hosts would skip): it would need an iOS build and
  adds little, since a device that leaves on purpose is already told by talking until its end.
- **Defect 3, #402's lock spares a visit unlocked at the Mac.** The darkening already tells the Mac's own unlock from a
  paired device's (rule 8's witness: the device's input at the locked screen in the 10 s before). Now every settled
  unlock while darkening is on is told to the lock (`.unlockedHere(own)`, last in `reading`'s actions;
  `PrivacyLock.unlocked(here:)`), and PrivacyPolicy, with Not if you unlocked it here meanwhile on
  (`HostConfig.lockNotAfterUnlockHere`, on; the coordinator gives it to the lock only while Darken this Mac's screen is
  on, `sparesUnlockHere`), starts no wait for a visit whose last unlock was here ("this Mac was unlocked here at the Mac
  meanwhile, so it won't be locked") and ends a wait such an unlock comes in. An unlock before the visit's first session
  does not count; a device's unlock after it does (the lock comes). With darkening off nothing is told, so the lock alone
  is main's, line for line.
- **Defect 7, lit at the raw unlock.** The 2 s were LockPolicy.Reader.settle, kept for the devices (macOS locks itself
  again 1 to 1.6 s after a return to the console). The reader's `unlocking` (every witness unlocked, the session
  dictionary included, while the reading is still locked) is now carried by the gate (`LockGate.unlocking`) and told by
  SessionLock (`onUnlocking`); the darkening decides rule 8 there (`raw`), with the same witness, and lifts then. If the
  witnesses say locked again before the settle ends, a takeback made then is undone ("this Mac locked again right after
  it was unlocked; its screen is dark again", the black up under the lock screen that shows); the settled unlock that
  follows never decides twice. Everything the devices see keeps the settle.
- **Defect 6, the black takes the Mac's own clicks while no device is connected.** Only an active event tap can keep an
  event from its app, and an active tap freezes all of the Mac's input when Accessibility is revoked while it is active,
  a forced restart the only way out (Apple developer forums thread 844416, FB24619068, on macOS 15, 26 and 27; thread
  735204): ruled out. Without a tap: while no session at all is connected (the wait after the last device leaves, and the
  hold for #402's lock), nothing of a device's can land on the black, so the black windows, now non-activating panels
  (`BlackPanel`: never key or main, never hidden when Sill is not in front), stop ignoring the mouse
  (`DarkenPolicy.takesClicks`, `.clicks(taken:)`), and the click that lights or locks reaches no app. With keys passing
  in the hold clicks go through, as that switch says; a device back lets them through before its input can arrive.
  Keys always go to the app in front, and every click while a device is connected reaches what is under it.
- **Defect 5, a key under secure input is noticed.** Carbon's EnableSecureEventInput keeps keys from every observer
  ("will not be echoed to other applications that might be using the event monitor target"), but the window server's
  count of key downs (CGEventSourceCounterForEventType, the HID system's state, readable with no permission: read here
  from an unprivileged process) still counts them. While the black is up the glue reads it four times a second; a rise
  while IsSecureEventInputEnabled with no key of Sill's own posted in the 2 s before (`OwnPosts`, which InputInjector
  notes at its one post function, a dry run too) is a person's key (`DarkenPolicy.hiddenKey`), for the rule as any
  other. It fails safe: InputInjector's source is the HID system's state, so its posts are counted too, and a rise near
  one is never judged. Whether the count rises under secure input only Noah's Mac can show (the probe's step below).
  The key itself still reaches the field.
- **Defect 12, VoiceOver locks the dark Mac.** NSWorkspace.isVoiceOverEnabled, observed while the black is up: turning
  on with no input of Sill's own in the 2 s before (a device that turned it on) locks the Mac, keys locking or passing,
  with Starting VoiceOver on this Mac locks it on (`HostConfig.darkenVoiceOverLocks`, on). VoiceOver already running when
  the screens darken is the owner's own setup and is left as it is.
- **Defect 13, the look ten times a second.** The look reads CGCursorIsVisible (the window server's shared state, no
  message) every `lookEvery` (0.1 s) on a task of its own while Sill holds a hide, instead of at the watchdog's beat (1
  s); a read of hidden does nothing more (no status update). After a display change the renewal still waits for the burst
  to settle (0.25 s).
- **What stays, and why** (one sentence each in the pull request): 4, macOS tells apps of a display only once it is
  configured, and the black window follows on the first main-actor turn after that; 9, the black must stay under the
  lock screen (2001), and the levels an app takes to be above everything are above the lock screen too; 11, no public API
  lets another app change the front app's Touch Bar; 14, re-applying a hide needs a show and a hide back to back, which
  Noah's trial verified, and a frame between them cannot be measured without a camera. Noah's (options in the pull
  request, mine first, nothing changed): 2 (a Core Audio process tap with `CATapMutedWhenTapped` would silence the
  speakers only while Sill reads it, back by itself when Sill stops or ends, but needs System Audio Recording, a new
  permission), 8 (Sill's windows under the black: a pairing code over it could let a stranger at the Mac pair), 10 (the
  watchdog's 10 s and its reopening).
- **The switches** (Settings › Devices; saved in me.saffer.sill.mac; `-SillSetAfter` takes each; the CLI's dry runs
  take `--darken-drops=cover|wait`, `--darken-voiceover=lock|pass` and `--lock-after-session=…,afterunlock`; no device
  sets them, away-quality AQ-D21 to D34): **Stay dark 30 seconds if a connection drops** (`darkenCoversDrops`, on),
  **Starting VoiceOver on this Mac locks it** (`darkenVoiceOverLocks`, on), and under Lock this Mac when the last device
  leaves, while Darken this Mac's screen is on, **Not if you unlocked it here meanwhile** (`lockNotAfterUnlockHere`, on).
  No switch for 6, 7 and 13 (each makes what the darkening already does happen sooner or reach no app; nobody would turn
  that off). The start line and the footnotes say the new behaviour.
- **Nothing on the wire**: no kind, field or case (Sources/StreamProtocol untouched); nothing on the device.

**Resumed 2026-12-07** (the run of 2026-11-29 was stopped for usage; #400 merged into main since).
- **Main 16a7d442 merged** (0f66f544): HostConfig, HostSettings and away-quality's check in conflict with Open Apps on the
  Virtual Desktop; both sides kept, `virtualDesktopApps` on its own line in the standard (AQ-VA1's pattern follows it).
- **The first gate run's six failures were the gate's, not the code's**: a client that stops reading on loopback is never
  found not draining (the kernel's 4 MB send and 8 MB receive buffers take the test pattern's few kB a second for hours),
  so the drop case is now a device silent 4 s before its end; and a synthetic host's Desktop drops a device's key unless a
  scripted pointer (SILL_TEST_POINTER_PATH) gives it a place to land, so the VoiceOver case now has one, and a verdict that
  the key reached InputInjector. The check's one reach failure (run 7's "still shows", 2 of more than 5 in 20000 random
  sessions, three looks in a row being rarer among run 9's new draws): the look is now drawn five times in eight.
- **Noah's answers of 2026-11-29**: (2) "switch that is off until someone turns it on": **Silence this Mac's speakers
  too** (`darkenSilencesSpeakers`, off; under Starting VoiceOver on this Mac locks it; macOS 14.2 and later). Turning it on
  asks for System Audio Recording (macOS's alert once, then System Settings), whose row is in Settings › Permissions
  (rule 16), with the switch's warning while it is not allowed. While the black is up, a private process tap of every
  app's sound, muted while read (`mutedWhenTapped`), in a private aggregate device whose IOProc drops each buffer:
  nothing is recorded, the output device's volume and mute are never touched, and the sound comes back by itself when
  Sill stops reading, quits or crashes. The rule is `DarkenPolicy.Speakers` (darken check, nine mutants); the access is
  read from TCC's preflight (no public call exists; a read never prompts), `unknown` where it is not found. No agent ever
  made a tap here: whether the speakers go quiet, and whether ScreenCaptureKit (Send Audio) still hears the apps a tap
  mutes, is `Scripts/privacy-probe/speakers.sh`, Noah's to run. (8) Sill's windows under the black: kept. (10) The
  watchdog's 10 s: kept.

## 2026-12-08: the holds read, two mutants settled, main 1dcc3a16 merged

- **Hold 2** (head 044223c9, before this merge): release build; both probes compile (`--build-only`, nothing run);
  checks darken 711/0, privacy 255/0, lock-policy 1432/1432, away-quality all, sill-displays 65/0; 12 new previews from
  the bare SillMenuBar binary; privacy live.py 48 of 48, desktop-check 106 of 106, headless-check 66 of 66; mutants
  darken 271 of 272, privacy 100 of 101, lock-policy 4 of 4, away-quality 17 of 17. **Hold 3** (head 6a117489):
  darken.py 95 of 95.
- The darken mutant that was not caught, "no warning while not asked", did not compile: it took `.notAsked` out of the
  warning's `switch`, which then was not exhaustive. Its rule is seen (the check reads the warning for every access, and
  a person sees it under the switch until macOS has asked), so the mutant now answers nil for `.notAsked` in a case of its
  own.
- The privacy mutant missed, "the switch's change never kept" (`setSparesUnlockHere` not storing the switch), was not
  equivalent: turned on or off between visits, the next visit unlocked here kept the old answer. No case read the switch
  after a change outside a wait; one now turns it on, then off, between visits and reads the next departure.
- **Main 1dcc3a16 merged** (0d2e311a; the merge commit names each conflicted file and how it was settled). StreamServer:
  main's eviction (`evicts`, Backlog) replaced the send's not-draining check, so the Mac's own drop for a stuck link
  marks its departure there (`.stalled`), and the silence drop keeps `.silent`. DarkenPolicy: the Virtual Desktop first
  (#460) holds the black at the end of either wait, Settings' or a drop's 30 s, until Sill's display has gone and the
  displays are still; an unlock here at the raw unlock now forgets that hold too (`decideUnlock`), as the settled one
  does on main. The darken check's new cases: a drop's 30 s ending into the hold with the clicks taken through it and let
  through before the lift, no hold when the Virtual Desktop went at its own 5 s, the raw unlock ending the hold and the
  settled unlock told to the lock once; main's Virtual Desktop cases read `old()` (run 9's clicks and the told unlock
  are read by their own cases). darken.py's `vddrop`: a drop while a device shows the test host's Virtual Desktop
  (SILL_TEST_VIRTUAL_DESKTOP, nothing made), at its 5 s (removed 25 s before the drop's end: lit at 30 s, no hold) and at
  30 s (both end together: the hold, lit a second after the removal).
- Hold 4 (the merged head): `next/darken-fixes/hold4.sh` through tools/heavy.sh, output `next/darken-fixes/hold4.out`,
  logs `logs/h4/`; the mutants run are those this run or the merge touched (darken 39, privacy 1, away-quality's AQ-D10,
  D11, D20 to D23, D27 to D29, VA1 and AQ-W*); every pattern of darken (288), privacy (101), away-quality (142) and
  lock-policy (197) found exactly once by a parse-only count.
- Hold 4's results (head 1f1aaa3d, 01:56 to 02:33): the release build; checks darken 748, privacy 259, lock-policy 1432 of
  1432, away-quality all, virtual-desktop 109,736, none failed; darken.py 101 of 101 verdicts; desktop-check 116 of 116;
  mutants darken 39 of 39, privacy 1 of 1, away-quality's 18 chosen, all caught.

## 2026-12-08: Wait before locking, 5 or 30 seconds

Noah tried Lock this Mac when the last device leaves (#402) in a test build: it locks 30 s after the last device leaves
unless one connects again, and he reconnected sooner each time. Once he saw the log: "It does work. Make it a choice of 5
or 30 like darkening has."

- **The choice.** `HostConfig.lockWait` (`LockWait`: `short` 5, `long` 30), **30 by default** in `standard` and `app` and
  in any HostConfig made without it, so no Mac's lock changes by itself. Sill.app's key `lockWait` (30 unless set), the
  CLI's `--lock-wait=5|30` (with `--synthetic` only, as `--lock-after-session`; another value ignored with its line),
  `-SillSetAfter '… lockWait=5'`. Settings › Devices: the picker **Wait before locking** (5 seconds, 30 seconds) under
  the lock's switch, shown while it is on, after its other switches. The Mac's alone, as the darkening's wait: no device
  sets it, nothing on the wire changes.
- **A drop still waits 30 s.** The lock's first purpose (#283) was that a connection that drops and comes back by itself
  does not lock the Mac. So a departure the darkening's test of run 9 calls a drop (`DarkenPolicy.dropped` of
  StreamServer's `Departure`: the Mac's own drop for silence or a stalled link, or an end after more than `leftWithin`
  of silence or stuck sends) waits at least `PrivacyPolicy.grace`, 30 s, whatever the choice; only a device that ended
  its session itself while the Mac heard it (Disconnect, Sill closed, Picture in Picture ending) gets the 5 s. The
  coordinator tells the lock (`PrivacyLock.departed(dropped:)`) at the top of its `onClientDisconnected` Task, which
  StreamServer's `unregister` calls before `onClientCountChanged`, and each Task with a `@MainActor` closure is enqueued
  on the main actor in the order it was made (SE-0431); a count with no departure told is taken as a drop, so the lock
  never comes sooner than 30 s unless the Mac knows the device left. With darkening off it is the same: the test is the
  server's, not the darkening's.
- **The lines and words follow it.** `lastLeft`, `cameBack`, `locking` and `lockUnderWay` say the wait under way
  (`waitingFor`); a drop that waits longer than the choice says "Privacy: the last device’s connection dropped; this Mac
  locks in 30 s unless one connects again."; the start line adds "(30 s after a dropped connection)" when the choice is
  5; the footnote: "This Mac locks 5 seconds after the last iPhone or iPad leaves (30 seconds if its connection drops,
  so one that comes back by then doesn’t lock it), and its display goes to sleep. …", and at 30 it reads as before.
- **A change during a wait** is the next departure's: the person changing it is at the Mac, and 5 picked 10 s into a
  30 s wait must not lock them out at once. (The darkening's own wait takes a change at once; the lock does not.)
- **With the darkening**, every combination (the darken check's new scripted cases, and I17 in its joint model):
  the lock comes at its choice after a leave and at 30 s after a drop; the black never lifts before the lock screen
  shows, and lifts at the later of its own wait and the lock's confirmation. Lock 5 after a leave with the dark's 30: the
  lock at 5 s, the black under the lock screen until its 30 s. Lock 5 after a drop: 30 s, the black held for it even with
  Stay dark 30 seconds if a connection drops off; a device back inside the 30 s finds the Mac neither locked nor lit.
  `DarkenPolicy.lockGrace` stays 30, now the lock's longest wait, the bound of the dark's hold.
- **A test host's** SILL_TEST_PRIVACY_GRACE replaces both waits, as it does the darkening's, so live.py's old cases run
  as they did; its new `choice`, `choicedrop` and `choicedefault` cases run without it.
- **Checks.** privacy: the cases (default 30, a leave at 5 with its lines, a return within 5, a drop at 30 and back
  inside it, an untold count, two devices with each departure its own count's, a told departure before a registration,
  a change during a wait both ways, a test host's wait, a choice longer than the drop's, the words), the random model
  with departures told as a drop, a leave or not at all and changes of the choice (I1 and I6 against the wait's own
  length), 14 new mutants and 11 updated. darken: the 16 combinations scripted with a return 15 s later, I17, 3 new
  mutants (and "speakers on by default" follows the init). away-quality: `lockWait` in `standard`, `app` and a
  HostConfig made without it, its log words, `validated`, never moved by a device, AQ-K1 to K8 (AQ-W1 follows
  `standard`'s new last line).
- **Verified** (hold 5, head 11dd09c9, 14:21 to 14:40; `next/darken-fixes/hold5.sh`, `hold5.out`, logs `logs/h5/`): the
  release build; checks privacy 295 of 295, darken 820 of 820, away-quality all; live.py 62 of 62 (choice: the lock 5.28 s
  after a leave; choicedrop: a drop said as 30 s, a device back 10 s later never locked, its own leave then locked 5.25 s
  after; choicedefault: `--lock-wait=7` ignored, 30 s without it); darken.py hold, keyleft, unlockhere and drop 15 of 15;
  mutants privacy 25 of 25 (the 14 new and the 11 whose patterns moved), darken 4 of 4, away-quality AQ-K1 to K8 and
  AQ-W1, 9 of 9; previews `pane-devices-lockshort-{light,dark}` from the bare SillMenuBar binary. Not run here: the
  privacy check's other 90 mutants (about 26 minutes; their patterns all found once by a parse-only count), and the lock
  in Sill.app itself (Noah's step).


## 2026-12-08: an unlock with no device connected keeps nothing for the next one

Noah's test (his word: "Fix the defect in 459."), with Darken this Mac's screen and Lock this Mac when the last device
leaves on: the last device left, a key at the Mac in the hold for the lock locked it, he unlocked it at the Mac with no
device connected, and the next device to connect, 0.3 s after the settled unlock, was never darkened: "unlocked on this
Mac itself; its screen stays lit until every device has left" was taken with no device to leave, and `takenBack` is
cleared only by a change of the sessions to none.

- **The rule now** (DarkenPolicy rule 8, `decideUnlock`): the Mac's own unlock while dark ends the waits and holds as
  before, and keeps the screen lit (`takenBack`) only when a session is connected at that unlock, until every session
  has left. With none connected nothing is kept; its line says so ("Privacy: unlocked on this Mac itself with no device
  connected; its screen is lit again.", `Words.takenBackNone`), and the next device to connect darkens as usual. A
  relock before the settle undoes only a takeback that kept something (`provisional`); with none there is nothing to
  undo and no line. A device that does not darken (at home under only away) connected at the unlock counts as connected,
  as the rule always read ("until no session at all is connected").
- **Checks.** darken: his log's sequence (the 5 s wait, the hold, a key's lock, the raw unlock 2 s before the settled one,
  a device 0.3 s after), the same at the settled unlock alone, the 5 s wait and a drop's 30 s cover at the raw unlock, a
  relock before the settle with none connected, a device connected at the unlock kept lit until it leaves, a device at
  home connected at it, an unlock while already taken back; three old cases (the wait, the Virtual Desktop's hold, raw
  and settled) now expect the new line; the joint model sets `takenBack` only with sessions; 6 new mutants, 2 updated.
  darken.py: the case `unlockcarry` (a host with the lock file: an unlock in the wait, then a second device darkens).
- **Verified** (2026-12-08, `next/darken-fixes/hold-uc1.sh` and `hold-uc2.sh`, logs `logs/uc1/`, `logs/uc2/`): on
  28930059 the release build; the darken check 850 of 850; its 9 mutants added or touched, 9 of 9 caught; darken.py's
  takeback, rawunlock, unlockhere and hold, 11 of 11 verdicts; run-all 88 of 88 passed (867 s). darken.py unlockcarry
  (with the lock notes delivered on cue, as nothing polls the lock file with no device connected): 3 of 3 on the fix, and
  1 of 3 with `takenBack = true` put back in the build (no line said, the second device never darkened: his log).
