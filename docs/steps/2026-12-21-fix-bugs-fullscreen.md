**Windows in the Mac's own full screen, and in Spaces no screen shows (2026-12-21, branch `fix-bugs-fullscreen` from `test-build-071` at 2eb97483, with `fix-576` (#583) and `fit-large-windows` (#588) merged in).**
Issues #456 (a second, white thumbnail; a tap on it leaves full screen), #457 (the lights cannot be brought up), #422 (an app in
full screen is in no list) and what was left of #346 (a window that streams is dropped when another Space shows).

- **Noah's decision, on trial** (2026-12-21: "Let's do A I will test it and see if I like it"): a picked window in the Mac's full
  screen streams as it is, where it is. Sill never takes it out of full screen and never moves it; the Mac's screen goes to that
  app; the picture has the shape of the Mac's screen, bars on the device. B took it out and fitted it, C had it in full screen on
  Sill's own display. The whole decision is `FullScreenPick.way`, one pure function of three lines; ask him after his test.
- **The white thumbnail, measured without a new test.** Noah's own Sill.log of 2026-11-29, 14:49 to 14:51 (the session #456 and
  #457 were written after), has it: Google Chrome in full screen on Sill's 1512 × 979-point display was window 396 at
  (1512,122,1512×857), and window 8173, untitled, of Chrome, on layer 0, at (1512,0,1512×158): its toolbar, which in full screen
  is a window of its own. "Window 8173 fullScreen: refused" (#457: Accessibility has no such window), then "Selecting window
  8173", "no Accessibility window matches", Chrome taken out of full screen as Sill's display went, "Start stream failed" (#456).
  Eight more sightings (2026-11-15 and 11-29), 115 to 158 points tall, over windows that begin at y 122 or cover the display.
  So the census's guess (a whole-screen helper) was wrong in its shape and right in its kind: `CatalogWindows.isStrip` goes by
  what was seen (untitled or the window's own title, the same app, exactly as wide, from no lower than the window to at least its
  top), and leaves the guessed shape out too.
- **A window in full screen begins under its toolbar** (y 122 for Chrome; under a MacBook's camera, y 33), so "covers the
  display" (`WindowRestore.coversDisplay`) never knew Chrome's. What is in full screen is now read from the window server:
  `SpaceReader` (SkyLight's `SLSCopyManagedDisplaySpaces` and `SLSCopyWindowsWithOptionsAndTags` by `dlsym`, as
  `SymbolicHotKeys`), 0.14 ms and 0.07 ms a Space on macOS 27.3, no permission. Tried read-only on this Mac: asked without the
  "invisible" bits, the second gives exactly the windows on the screen, never a closed, minimized or hidden one. No public call
  says which Space a window is in. Without an answer (a macOS without the calls) the list goes by places alone (`covering`).
- **The list** (`CatalogWindows.look`): the windows on the screen as before, less the toolbars' windows; a window in full screen
  also while another Space shows, marked (`WindowInfo.fullScreen`, additive); while an app's full screen shows, the windows of the
  desktop it covers. The last is needed by the decision itself: as the Mac's screen goes to the picked app, every other window of
  that display left the on-screen list, and a device had no way back but a swipe. And the window a device watches, for as long as
  it is open in some Space (#346: never a time limit; closed, minimized or hidden, it goes as before).
- **The picture.** Of a window in full screen a window capture would show it without its toolbar, menus and sheets, so its part of
  its display is captured with its app's windows alone, as the stage captures Sill's display (`WindowCatalog.appFilter`; another
  copy of the app: the whole display less Sill's and macOS's own, #331). The part is the window with its toolbar's window: all of
  the display, less a MacBook's camera strip, or its half beside another app. While another Space shows: the window alone, as it
  last drew itself. Made again when that changes (`FullScreenPick.Follow`, asked at every look; `activeSpaceDidChange` makes one
  at once under the AppKit loop).
- **A Space brought back** (`FullScreenPick.Coming`, `bringSpaceForward`): for a pick, a touch, a menu or a light of a window no
  screen shows. Accessibility first where it lists the window; else the window server's `_SLPSSetFrontProcessWithOptions` with the
  window's number, for Accessibility lists only the windows of the Spaces that show, and an app with another window on the screen
  is not taken to its full screen by being activated. The other after a second, given up after 2.5 s with a line. No event is
  posted, no app is opened (Launch Services would trip a Focus automation, as in 2026-09-23's note). Input waits meanwhile and, if
  the window does not come, lands nowhere: what shows there is another window.
- **The lights** (`press`): by the window's ID, listed or not. On a device a window in full screen shows Exit Full Screen with the
  arrows inward, VoiceOver says it is in full screen, and Aa is dimmed for it (nothing sizes it).
- **Bring Windows to the Desktop** (on by default): a window in full screen streams by itself at once, without the Desktop first;
  tapping one that is in full screen on Sill's own display no longer takes it out (#456's second half). A window of a covered
  desktop has that desktop brought back, then comes as any.
- **Not changed:** a window Sill put on its own display and that goes into full screen there (its green light, a video) stays the
  stage's: a crop of the device's shape, and out of full screen before it goes home, for its display goes. In regular mode a
  window Sill had sized and that went into full screen keeps that size when it leaves it later (`WindowRestore`, "left as it is").
- **Verified by 2026-12-22** (no real app was put in full screen: it would take over this Mac's screen). CI green on 656ff1f8 (138 pure
  checks, both apps built). `full-screen-windows` 583,838 checks, its mutants 104 of 104; `catalog-windows` 107 and 46 of 46;
  `stage-capture-windows` 17 of 17; the mutants this branch added or changed in `compatibility` (5), `protocol` (5) and
  `stage-release` (W4) all caught. The host on a stand-in Mac with Spaces (a scratch copy of the bug reproductions' false Mac, on
  loopback, no window server): 137 of 140 expectations in 20 cases, against 16 of 49 in five of them before the change. The three that
  failed were the stand-in's: it ran the host under `dispatchMain`, where `HostShutdown.begin` traps and the real path has
  `app.run()`; and it let the host ask this Mac how many copies of Safari and Notes run, so with Noah's own open the display was
  captured whole (#331's way, which so was seen to work). `SillHost --print-windows` on this Mac, two screens: the four windows a
  person sees listed, and nothing else. Photos of the lights on the Duo (iOS 27.1), six cases: the words on two lines, the
  circles in one line.
- **#583's later commits** (a window's home is a place on its own screen, ebaf8d6f) are not in this branch yet: it has `fix-576` to
  74f8ef89.
