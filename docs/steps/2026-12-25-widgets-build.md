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
- 2026-12-27: **a widget still only opens Sill on Noah's iPhone Duo, and the cause was not known then (below)** ("The widget just opens the app. It didn't open Chrome or
  Claude or whatever else I clicked within the widget or the virtual desktop"), with a build that passed the end-to-end run on a simulator (18 of 18).
  - Measured: that night's log of the Mac holds three requests that came within two seconds of Sill coming to the front (Chrome once, Photos twice), all
    carried out, and none in the 5 times the iPhone connected or came back after them. The button's requests look the same there, so the log cannot say
    whether a widget ever asked. Both programs are signed with the one App Group. The way from the request on is the button's too, and the button works;
    what is the widget's alone is the link: whether iOS hands it over, and whether its pass is the shelf's.
  - So no mend yet, but lines: each link and press that comes, each one let be and why, and each way one ends go to the Mac's log by the device's own line
    (`ClientStats.note`, which every Mac since #472 writes; nothing new on the wire), and a Debug build keeps them with each time Sill came to the front
    (`QuickOpenRecorder`). A tap with "Sill is in front" and no line after it brought no link.
  - Never played by the simulator run, which has Sill open its own link: a link from outside Sill, Sill not running, a session ended while Sill was away,
    another Mac's session, Settings open, a locked device, and a widget itself.
  - Known, by design: Desktop, while the Virtual Desktop shows, asks for nothing, and so does Virtual Desktop. To the person that is "it just opened Sill".
- 2026-12-27, later: **the cause, and the mend.** A tap on an app's icon opened the widget's own link, the Desktop, not the app's.
  - Measured, his trial with Sill closed: a tap on Chrome connected and asked for the Desktop alone; Sill opened from its icon connects to nothing. So a link
    came and its Mac was honoured. Played through the app's own reader and rules (`quick-widget`, "A tap on the wide one"), Chrome's link asks the Mac for
    Chrome, with Sill closed, connected there or to another Mac; the link of the rest of the widget gives his log exactly. The app was not lost in Sill.
  - Why: the icons were drawn with `widgetAccentedRenderingMode(.desaturated)`. From iOS 18 on, a Link that holds such a picture is no Link, and the
    `widgetURL` opens instead: Apple's forums, 763804 (an Apple engineer says it is being worked on, December 2025) and 795408.
  - The mend: `.fullColor`, which leaves the Link alone, and in Tinted and Clear the icon's colours are taken away by Sill (`QuickAppIcon.grey`). Laying a clear
    Link over the picture, the older way round it, is reported not to hold on iOS 26. A rule keeps every other mode out of iOSClient; it fails on 8b92f2adf.
  - Not shown on a device: no test here can tap a widget on a Home Screen. The next build's line in the Mac's log tells: after a tap on Chrome, "a widget's
    link asks for an app" is the mend holding; "asks for the Desktop" is iOS still opening the widget's own link.
  - A widget already on a Home Screen keeps what it drew until it is told: `QuickOpenShelf.toldKey` has a new name, so Sill tells them once as it leaves the front.
- 2026-12-27, morning: **Virtual shows the Virtual Desktop from any display** (Noah: it "only works from Desktop 2"). The cause and the Mac's half are
  `virtual-by-name`'s (docs/steps/2026-12-27-virtual-by-name.md, merged here): the step from his 75 Hz display was dropped by the Mac each time, because its picture was
  just starting again, and Sill waited for a list that never came.
  - By its name now, in one ask, to a Mac that says `desktopByName`; its connection's hello says `desktopStart` 2, so it starts there whatever stop was shown last,
    with no other display first. Where it shows, nothing is asked.
  - To an older Mac, still by steps: one not shown goes out again after 3 s (4 onto the Virtual Desktop, whose display may be in the making), twice at most, and is
    looked at with the Mac's answers to the pings, for no list comes.
  - Every door goes through the same rule: a widget, the Control Center button, Sill's icon (#707, once it merges this).
- **Sill itself is no app to open** (Noah: "remove the ability to launch Sill in the widget"): his tap on it crashed Sill for Mac (`sill-never-itself`). It is on no shelf,
  one written before included, and not remembered; the next app takes its place. A square widget set to it is its Mac's Desktop, in its words and by its tap; a wide
  one drawn before has the old icon until iOS draws it again, and that icon's link opens the Desktop.
- 2026-12-27, on Noah's iPhone Duo with build 4403: **the mend of a tap on an app holds** ("The widget opened Chrome"; "Otherwise launching apps from the widget
  works flawlessly"). So iOS follows the icon's own link once it is drawn in full color. This is the device's word the notes above waited for.
- 2026-12-28: Desktop, while the Virtual Desktop shows, goes to the Mac's main display now (docs/steps/2026-12-28-widget-desktop.md).
