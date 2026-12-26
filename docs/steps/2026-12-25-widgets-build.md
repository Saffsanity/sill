**Sill's widgets and its Control Center button (2026-12-25, branch `widgets-build`, stacked on `widgets-groundwork`, with `mac-kind` merged in).**

Noah, 2026-12-25, on the mockup: "A with the correct icon. I'd like options A, B, and C to all be available. Let the user choose
between favorites and the ones you used last. White as other widgets do. At once. [...] The only thing I would add is anywhere
that a Mac icon is shown, it should look like the Mac itself." His sixth question, the list of Macs when Sill's icon is held, is
open: not built.

What: the extension SillWidgets. "Mac" (the square one; on the Lock Screen inline, round and wide), three wide ones, each an
entry of its own in the gallery so that each shows its own picture there: "A Mac and Its Apps", "Places First", "Several Macs";
and from iOS 18 the button "Open a Mac". #547's extension (2026-12-15) gave the target its shape; its links and its intent did not hold.

Decisions:
- What a widget shows and opens is one pure type, `QuickWidget`, from the shelf; the views draw it, and a check reads every tap's
  link back through the app's own reader.
- A widget whose Mac was forgotten says "Pair a Mac". It never opens another Mac in its place. Until a Mac is chosen it is the one
  used last.
- Favorites or Used Last: the shelf holds both lists whole; the chosen one goes first, the other fills the rest.
- An app chosen under Open keeps its name in what iOS stores, so its widget keeps its words when the app has left both lists.
- Battery: every timeline is one entry that never ends. The app tells iOS to draw again as it leaves the front, and only when what
  the widgets draw from has changed since it last told (`QuickOpen.face`, kept in UserDefaults, so a launch or a crash between
  loses nothing). Only a shelf that cannot be read yet, before the device's first unlock, is asked for again, every 15 minutes.
- The button's action is an OpenIntent in both targets, which iOS runs inside Sill: no link, so nothing for another app to open.
  `QuickOpenDoor` gives it to the Sill window used last, or keeps it for the first one while Sill starts.
- The apps' icons are files beside the shelf, named by their content, written when Sill leaves the front or a session ends.
- TestFlight's and the nightly's archives are made without signing, which leaves out the entitlements, and an export then gives
  an app no App Group: the widgets would be there and know no Mac. release-ios.sh signs the archive for its entitlements alone,
  and refuses an .ipa that lost the group.

Verified and not verified: the pull request says.
- Sharp icons: a Mac sends an app's icon 64 pixels square, which a widget draws at up to 150. So the device names the few apps
  its widgets show in its second's stats (`ClientStats.sharpIcons`, SharpIcons) and the Mac sends those again at 160, once. No new
  kind; an older Mac skips it and the icons stay a little soft.
- Read by a second pair of eyes before anybody tested it (2026-12-26; the four mends of quick launch itself are in the groundwork's step file):
  - The button's press was lost when Sill ran without a window: `QuickOpenDoor.taker` stayed the closed window's. A taker says now whether it took the request.
  - A new pass (the shelf made anew) left the widgets with links that open nothing, for `QuickOpen.face` knows no pass: they are told again with one.
  - Names and icons are `privacySensitive`: iOS covers them on a locked device for whoever turned Lock Screen Widgets off there. Nothing changes otherwise.
- 2026-12-26: the button's action asks for the device to be unlocked first (`authenticationPolicy`, `.requiresLocalDeviceAuthentication`:
  this device, not an unlocked Apple Watch in its place). It is the one action Sill has here: a widget's tap is a link, and the five
  forms (`WidgetConfigurationIntent`, `ControlConfigurationIntent`) hold choices and cannot be run. `quick-widget`'s rules read every
  Swift file of the app and the extension, so a new action needs the line too.
