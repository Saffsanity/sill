**When macOS stops the screen capture, Sill for Mac starts it again by itself, and says so (2026-11-29, branch
`capture-restart` from main at 22ab5a3).** Noah, 2026-11-29, about two faults people reported: "Look into fixing both."
This branch has one of them: after macOS stops the capture, Sill for Mac streamed nothing until a person restarted it or
picked again. Two reports: one by mail (Sill for Mac 0.6.1 on a Mac mini, 1920×1080 at 1x, an iPad on 0.6.2: nothing
for 4 h 40 min, through several reconnects, until Sill was quit and reopened), and a comment on issue #318 (0.6.2 on a
Mac mini, the whole Desktop at 1920×1080: macOS stopped the capture six times in 20 minutes, each time until the
device connected again or picked).

## The cause, as read in the code (main 22ab5a3)

- `capture.onStopped` (StreamCoordinator) printed "Capture stopped: …" and selected nothing; nothing ever started a
  stopped capture again but a device's pick. A device from 0.6 on asks for the Desktop again at once when the Mac
  stops the Desktop it streamed (DiscoveryPolicy, issue #69); an older one (the #318 comment's iPad was on 0.5.1)
  does not, so its Mac streamed nothing until it reconnected or the person picked. That is the whole of report 2.
- Report 1 is the same stop followed by a hang. `select` begins `guard !switching … else { return }`, without a
  line, and three ScreenCaptureKit calls inside it were waited for without a bound: the stream's `startCapture`, its
  `stopCapture`, and the window list's `SCShareableContent` (`refreshWindows`). The log: −3821 at 15:45:59, the select
  of nothing, then 0.4 s later "Capture stream stopped (current)" with −3805 (the connection to macOS's capture
  service interrupted). "current" means a new stream had been made in between: the 0.6.2 iPad's own Desktop request,
  answering the list that said nothing streams. That stream's start then neither answered nor failed (no "Capture
  started", no "Could not start"), so the switch never ended and `switching` stayed set; every pick after it (each
  reconnect's, the iPad's ask every 10 s) returned at that guard without a word, and the stats said "nothing
  captured" each second for 4 h 40 min. A new process captured at once.
- Still a guess: why macOS stopped the capture on those two Macs (both Mac minis at 1x: a display that sleeps or drops
  off is likely, but the #318 Mac stopped once 4 s after a start, and its iPad sent input 2 s before another stop); and
  whether a new stream in the same process can work after −3805 (public developer reports: a new stream in the same
  process works again after sleep and after a stop from the menu bar; after a fault of macOS's capture service,
  capture stayed broken until restarts). Nothing here depends on either.

## What it does

- `CaptureRestart` (new, pure; `Tests/checks/capture-restart`): when ScreenCaptureKit's stream stops by itself, the
  host starts again what streamed. By its code: the system's (−3821), an interrupted or lost connection to the capture
  service (−3805, −3804), a window or display gone (−3815, −3814, −3813), no answer in time, and any code it does not
  know are started again; a person's stop at the Mac (−3817, the menu bar's screen sharing control) and a refused
  permission (−3801, −3803) are not. Never while no device is connected, while this Mac is locked or another user is
  on its screen (LockPolicy decides then), nor while quitting. The first try 0.25 s after the stop (a restart in
  place: the devices keep their last picture for that moment; after an interrupted connection nothing is selected
  first, so they are told at once), the next 1, 2, 4, 8 and 15 s after a failed one: six tries in about half a minute;
  a stream that ran 10 s begins a new count, so a capture stopped every few minutes is started again every time. Each
  try looks at the windows and displays afresh first and wakes a display that reads asleep (DisplayActivity, a new
  `DisplayWake.Activity.captureRestart`); a window a fresh look does not find is not tried again; the Desktop goes to
  a display that is there, and with none on it waits for a change of the displays. After the sixth it gives up and
  says why; a pick (a new connection's too) is served as always, and a change of the displays makes one more try.
- `AnswerWithin` (new, pure): a call that answers through a callback, waited for at most so long. `WindowCapture`'s
  start is waited for 5 s and its stop 3 s; a stop that comes while the start is waited for fails that start at once
  (so the switch learns of it); a stream given up on sends no frame on, and one that starts late is stopped.
  `WindowCatalog`'s look at the windows is waited for 5 s, and while one is unanswered no other is asked for 30 s but
  a try's own (so unanswered calls do not pile up two seconds apart). So no ScreenCaptureKit call can keep the
  coordinator's switch set for good any more.
- Words. Log, after the existing "Capture stopped: …": "Capture: macOS stopped it (SCStreamErrorDomain -3821);
  starting the whole desktop again in 0.25 s (try 1 of 6).", "Capture: the whole desktop streams again, 0.7 s after
  the capture stopped (try 1 of 6).", "Capture: … didn’t start again (…); trying again in 2 s (try 3 of 6).", and at
  the end "Capture: gave up on … after 6 tries in 33.3 s: macOS’s screen capture isn’t answering Sill. Quit and reopen
  Sill to stream again." (only when the capture service did not answer or was interrupted), "…: macOS keeps stopping
  it. A pick on a device tries again.", or "… (reason). A pick on a device tries again."; "Capture: stopped on this
  Mac, not by macOS (SCStreamErrorDomain -3817); Sill won’t start it again until a device picks something." The menu,
  under "iPad Connected" while nothing streams (`HostStatusSnapshot.captureNote`, StatusText): "macOS stopped the
  capture. Starting it again…", "macOS’s screen capture isn’t answering. Quit and reopen Sill to stream again.", and
  so on; the log's "Status:" line follows it.
- The wire: unchanged. A device learns what it always learned: `active` in the window list (nothing streams, or the
  source again after a restart), kind 16's `stream`. Older devices see only what they saw at any restart.
- TEST ONLY: `SILL_TEST_CAPTURE_STOP` scripts a --synthetic host's test pattern as macOS's capture can go
  (`SECONDS:CODE`, `start:CODE`, `hang`, `ok`, each `*N`); `Scripts/capture-check/live.py` runs seven cases on it.

## Decisions taken (for Noah to confirm)

1. Sill does not restart itself. The certain cure for report 1 was a new process; whether a fresh stream works in the
   same process after −3805 is not certain, so Sill tries six times and then says plainly to quit and reopen it. The
   question for Noah is below.
2. A try wakes a display that reads asleep, or none on, as a key would (DisplayActivity). On a Mac whose display drops
   off when it sleeps, the display then comes back on when its capture stops while a device streams.
3. The timings: 0.25, 1, 2, 4, 8, 15 s; 10 s of running begins a new count; 5 s for a start or a look, 3 s for a stop.
4. A person's stop at the Mac (−3817) is not started again by the Mac. A device from 0.6 on still asks for the Desktop
   again at once when its Desktop stops (#69), which the Mac cannot tell from a person's tap: that undoes the stop.

## Verified

- CI on the pull request (#453), from its head 081aebd1: `swift build -c release` of the whole package (Sill.app's
  code too), every pure check (`capture-restart` 265 ok, 0 FAIL; `display-wake` 277, the new activity's cases among
  them), the iOS build and the CLI run. Its earlier runs found two compile errors in the new check (a mutating call on
  a temporary; a helper named like Darwin's `clock()`), a random model that gave up once in 20,000 runs (a stop came
  without a start before it, which began a new count every time: a stop now comes after a start, as on a host, and
  the runs give up 288 times, 178 of them with the quit-and-reopen words) and one wrong expectation (a domain ending
  in a dot); all fixed.
- The cause, by reading main at 22ab5a3 against both logs (above).
- On this Mac (2026-11-29, 20:22 to 21:55, on f00201ad's code): `swift build -c release --product SillHost`;
  `capture-restart` 265 checks and `display-wake` 277; every mutant of both found (59 of 59, 86 of 86);
  `Tests/checks/run-all.sh`, all 80 passed. The gate `Scripts/capture-check/live.py` on synthetic test hosts read
  32 of its 34 verdicts on its first run, and both misses were the gate's own. A list's time was read from the
  client's clock, which starts at its connection, so the list sent at a person's stop read as before the stop.
  And the locked case's script ran out of failing starts (a try makes two: in place, then anew), so the lock's
  own start of the lock screen for the device succeeded and ended the plan as a return before the third try's
  time. With an allowance for the clock and every start failing: 34 of 34, the third try not made and "Capture:
  not starting it again: this Mac is locked …" said at its time. Nothing in the app changed for it.

## Not verified

- The real ScreenCaptureKit path: compiled and read, never run (no agent captures this Mac's screen). Which codes macOS
  gives for a display turned off or asleep, and whether a new stream works in the same process after −3805: the steps
  for Noah find out.
