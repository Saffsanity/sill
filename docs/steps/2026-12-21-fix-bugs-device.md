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
