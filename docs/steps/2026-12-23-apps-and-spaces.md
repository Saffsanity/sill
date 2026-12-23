**Windows minimized to the Dock stay in the list, and the Desktop button goes back from a full-screen app (2026-12-23, branch `apps-and-spaces` from `test-build-071-fixes` at f0c379db).**
Noah: "If an app is minimized it should still show in the menu launcher. If fullscreen is enabled, that app should be treated
as a "mac virtual desktop/display" as it currently is with the recent changes. The change I want is that clicking the desktop
button gets you back to the original desktop you launched it from. Right now, you need to do a 3 finger swipe back to the
desktop even if you cycle the button." He confirmed four readings of it: "the menu launcher" is the Apps list and its row of
thumbnails; a minimized window's thumbnail is its last picture or its app's icon, marked; the original desktop is the very one
the app was opened from (the third of several, not the first); the first press goes back, later ones step as before.

- **Which windows are minimized** is read from the window server by the call that already reads the Spaces (`SpaceReader`), asked
  for the windows with its own mark of a minimized one (bit 60 of their tags): 0.07 ms for every Space at once, no
  permission. Tried read-only on this Mac (27.3): of 11 app windows on no screen, exactly the one Accessibility called
  minimized. One reading of one window: on a macOS where the mark differs, none is listed, as before.
- **The list** (`WindowCatalog.listed`) is what it was (`infos`) with those windows among them, each in the place it had,
  `WindowInfo.minimized` true. `infos` and `windows` stay without them, so nothing that streams, launches, restores or
  follows a window meets one that no screen shows. ScreenCaptureKit is asked for every window once for each newly minimized
  one, not at every look. A tab rule (#366) got better by it: a window minimized as another of its app shows at its place is
  not taken for a switched tab.
- **A pick** brings it out of the Dock by Accessibility before what streams is touched (`bringOutOfDock`), then is a pick like
  any: what streamed goes on for the half second that takes, and stays if the app says no. So does a thumbnail with Bring
  Windows to the Desktop on. A later pick meanwhile wins.
- **Minimized while it streams.** Before: the window left the list, nothing streamed, and the device asked for the Desktop two
  seconds later. A device asks only once the window is off the list, so now the host shows the Desktop itself, at once. A
  window on Sill's own display (Virtual Display on) that is minimized keeps streaming an empty picture, as before: not changed,
  put to Noah.
- **Back from full screen** (`DesktopReturn`): a pick of an app in full screen marks its display; the button goes back to the
  desktop that display showed last (`MacSpaces.covered`, which the list went by already), by bringing forward the window that was
  in front there, with the call that brings a full-screen app (#591, no event posted). A desktop with no window has nothing to
  bring forward: then the Mac's own shortcut Move left (or right) a space, as a device's three-finger swipe posts it, one Space
  at a time, the pointer put on that display first. SkyLight's call that sets a display's Space was not used: the Dock
  keeps the Spaces and is not told.
- **Why a word in the list and kind 47, not simply the Desktop's pick.** A device picks the Desktop by itself before every
  swipe made over a window (a gesture shows only there). Had that pick gone back, a swipe left of the full-screen app would have
  landed one Space too far. So the list says `desktopReturns`, and the button then sends kind 47, with one display too. An older
  device keeps the old behaviour on the first press.
- **An app in full screen that no device picked** (the Mac's own person's, a video) is stepped past, as before.
- **The device**: the thumbnail dimmed under the Dock's mark, or the app's icon; the yellow light says Bring Back; the Apps list
  says "Minimized" beside an app whose windows all are, and goes through an app's other windows first.
