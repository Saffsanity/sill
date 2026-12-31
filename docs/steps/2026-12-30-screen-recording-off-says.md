**Your device says when macOS no longer lets Sill record the Mac's screen (2026-12-30, branch `screen-recording-off-says` from main at 68619031d; #505, its third question).**
When macOS withdraws Screen Recording (the person turned it off, or macOS asked again and nobody was there to answer), the capture stops
with ScreenCaptureKit's -3801 and none starts again. The Mac knew: `CaptureRestart` put it in the menu's words. Nothing went to the
device, and someone away from the Mac looked at an empty panel.

Two more things came out of the reading:
- The menu's words did not last. While nothing streams a device asks for the Desktop by itself every ten seconds; the host takes that as
  a pick, and a pick ends the rule's words. So the Mac, too, went back to "Pick a window on the device to start streaming."
- Settings › Permissions' row, the menu and the menu bar's glyph went by `CGPreflightScreenCaptureAccess` alone. That is macOS's
  answer to this process, and nothing says it changes in a process that runs while the permission is taken away. A capture refused with
  -3801 is the better witness.

What changed:
- `CaptureRestart.refused`: a capture macOS refused for want of the permission, at a stop, at a try, or at a pick (`startFailed`), until one
  starts; a pick does not end it. `recordingOff` is that or macOS's own no, and never while something streams (a capture that runs says more
  than either answer; the entitlement #505 speaks of is granted by another row, with the preflight still at no).
- `HostStatusSnapshot.screenRecordingOff` is it; `PermissionsModel.screenRecording` counts it, so the row, the menu ("Screen Recording Is
  Off") and the glyph agree with what the devices see.
- Kind 16's `screenRecordingOff`, `true` or left out (docs/COMPATIBILITY.md): an older device skips it. Not in the Mac's words, as
  `audioNote` is: a yes, which each device says in its own language (`ScreenRecordingOff`, iOSClient/AwayCopy.swift), where the link's line
  goes over the stream, and to VoiceOver once.

Not done, both Noah's: whether to ask Apple for the entitlement `com.apple.developer.persistent-content-capture`, and the answer to #505.
How often macOS 26 and 27 ask again is not known: Sill's log now says "Screen Recording: macOS doesn't let Sill record the screen" with the
time, which is the instrument for it.

Checks: `capture-restart` (a refusal through a device's own asks, tries and picks; where the three programs read it, as text), `away-copy`
(when the line shows, its words), `compatibility` (said only while so, kept, skipped by an older device), `wire-registry`; the gate
`Scripts/capture-check/live.py OUT refused` on a synthetic host. Photos: `Scripts/harness-photos/recording-off.cases` (not taken).

## Its first whole run: three mutants nothing caught, and a test that scripted one refusal too few (2026-12-30, evening)

- capture-restart's new rules read StreamCoordinator.swift from the tree, while the wiring above them reads it by
  `SILL_CHECK_COORDINATOR`, which is how a mutant of the coordinator reaches the check. So three mutants of the new wiring (a
  pick macOS refuses not looked at, the devices never told, a stop's refusal not said) changed a copy nobody read. The new
  rules read it by the same path now: 315 ok, the twelve O mutants caught.
- `live.py refused`: 10 of 11 verdicts. The one that failed ("still so after the ask macOS refused") was the script's: a start
  that fails is tried once more by the host ("Trying once more."), and the script refused one start and let the next run, so
  the retry started the capture 3 ms after the refusal and the Mac rightly took the word back. On a real Mac the retry is
  refused as well. The script refuses both now. Not run again here: it needs the built host; the board's job runs it.
