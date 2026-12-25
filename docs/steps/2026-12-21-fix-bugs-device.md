**One window one session on the device, which way a remote dial went, Space on an iPad's keyboard, and the way a swipe goes (2026-12-21, branch `fix-bugs-device` from `test-build-071` at 2eb97483 with `fix-071-keys-2`, #582, merged in).**
Four reports (#359's device half, #525, #471's first part, #334) and DEFERRED item 10.

**#359, windows that kept their sessions.** Every Sill window has a `StreamClient` of its own, which heard only of the whole app
going to the background. With another window in front (an iPad, the iPhone Duo, Sill for iPad on a Mac) a closed window's client
lived on, session, automatic reconnect and all, with nobody able to see it. The repro agent showed it on 0.7.0 and on the test
build (two windows, one closed: two devices still, and both back 3.2 s after Sill for Mac opened again), which is the
reporter's log. Now (`WindowSessionPolicy`, `StreamClient+Window`, by the window's own scene):
- *Gone* (`UIScene.didDisconnect`: closed, or let go by iOS to free memory): the session, the reconnect, a pairing and the
  searches end at once and for good, as the person's own Disconnect. The window that comes back for it is a new one with a new
  client. Should its views turn up in a window after all, it lives again.
- *Out of sight* (`didEnterBackground` of the scene): ten seconds, then the session ends from this side as #379's does and its
  reconnect waits for the window (`reconnectAtReturn`), which goes back to what it showed. Kept as long as they last:
  Picture in Picture, Stay Connected in the Background, a transfer of files. No automatic dial and no new search nearby (AWDL)
  meanwhile; the time out of sight does not count against the reconnect's 120 s.
- Ten seconds because that is about what the whole app gets: some 5 s from iOS, then 4 s from the Mac (8 s away). The app in the
  background is every window out of sight and nothing changes there: iOS has Sill suspended before the ten seconds are over,
  and a look that comes more than 2 s late ends nothing, since the window may be on its way back that moment.
- A window counts as out of sight only while its scene's state says so too, looked at again before anything ends.

**#525, which way a dial went.** Its reporter wrote on 12-15 that 0.7.0 works, so no second dial tied to the tunnel (the
orchestrator's word). What stays is that nothing on the iPhone said iOS had sent Sill's connection outside the VPN. A dial that
fails in silence, or to a stranger, now has a line under its words: "Sill tried 100.101.102.103 over cellular, not through your VPN."
Copy beside it takes every address in order (what kind it is, the way it went, how it ended, how long), this app's version, the
device's model and system, and whether a VPN's tunnel is up: no Mac's name and no address, since it is for a public issue. The
same for a connection that worked, by a long press on Settings' "Connected through Tailscale.". `NWPath`'s own reasons are said
too: cellular data off for Sill, no network.

**DEFERRED 10.** A Mac paired at home while its Remote Access was off sends no addresses, so a dial from away had nothing to
dial and ended as "didn't answer. It may be asleep". Now: "This iPhone has no address for ‹Mac› away from home. Turn on Remote
Access in Sill's Settings on the Mac, then connect once at home." The automatic reconnect no longer dials nothing for two
minutes and then says it stopped trying: it waits for the Mac's row.

**#471, Space.** docs/hardware-keyboard-plan.md, "#471".

**#334, a sideways swipe in Mail.** addhumal's lead held: `NSEvent.isDirectionInvertedFromDevice` is CGEvent's unnamed field 137
(of fields 100 to 170 the only one that changes it; it survives the event's data), Sill never set it, and an app works out a
swipe's way from it. `ScrollMark` sets it on every event of a gesture and its coast. With Reverse Scrolling on the device the
deltas go against the fingers, and marking those too would have turned swipes that are right today, so a gesture the device
turned around says so: `InputEvent.scrollGesture`'s optional `reversed`, which an older host skips.

**Verified (2026-12-22, macOS 27.3, before main was merged in):** `swift build -c release` and the iOS app; the pure checks window-session
(211 cases), dial-report (111), scroll-mark (52), hardware-keyboard, remote-rules (300); every mutant of window-session (44), dial-report (40),
scroll-mark (12), hardware-keyboard (54), browser-wait (26) and remote-rules' new and touched ones (12). `Scripts/keyboard-check/live.py`
22 of 22, with three swipes across: only the one Reverse Scrolling turned around says "against the fingers". A swipe's events built and read
back as an app reads them, three runs: the fingers went left and the app hears left. In the Duo's simulator a Mac with no address: the
reconnect dialed nothing for 20 s, and a tap said the new words; and, told that it is an iPad with Full Keyboard Access on, iPadOS's focus
was on the picture and Space reached the Mac (0.7.0 typed it there too, so the simulator never showed #471's fault).

**The windows of #359 were never seen to work.** All five simulator trials of 2026-12-22 (a window behind another for 10 s, with Stay
Connected and without, a window closed in front and behind, Sill put away for 3 and 25 s) ended within a second or two, because the Debug
build itself ended: `StreamScreen.coverDecisions`, a line of the Debug console alone, wrote a null rectangle's infinite edge as an `Int`. main
has the same line (a crash report of 2026-12-23 names it). It is mended here; the trials have not been run again. No photo of the line under a
failed dial was taken either (the simulator had stopped).

**Main merged in (2026-12-25; 91f081a2).** Nothing of this branch was in main in another form (#582 and #581, which it stood on, are). Conflicts, both sides kept:
`HostSettingsPanel.swift` (main's `BackgroundStay` has the switch's title and footnote; the sentence about several windows follows it),
`InputOverlay.swift` and `TrackpadView.swift` (a coast has main's `rate` and this branch's `reversed`), `project.pbxproj`,
`Scripts/keyboard-check/live.py` (the swipe is a part of its own, `swipe`), hardware-keyboard's check, mutants and README, COMPATIBILITY,
BUILD-AND-RUN and LAYOUT. What main changed under it:
- *Stay Connected in the Background is on unless turned off since 2026-12-22.* The rule here is as it was, so by default a window nobody can
  see now stays connected while Sill runs on, as it does on main, and only with the switch off does it let go after ten seconds. A closed
  window's session ends whatever the switch says. A window kept that way still takes its picture (`DeviceTakes` goes by the whole app).
- *The picture holds the keyboard all session (the standing hold).* iPadOS's focus is asked for as a hardware keyboard is attached, which
  now is the usual moment.
- hardware-keyboard's mutants M1 to M3, M7, M8, M11, M12, M17, M18, M24, M25 and M28 had matched nothing since that hold came: written anew.
Checked on 2026-12-25 with no build of the apps on this Mac: the pure checks the files belong to, a type-check of every file with a conflict
and of the others touched (the iOS ones as Debug and as Release), and that every mutant's pattern is found once. No mutant was run.
