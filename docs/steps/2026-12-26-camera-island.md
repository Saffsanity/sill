**The style around the camera on iPhones with a Dynamic Island, upright and sideways; it starts as Mac Battery (2026-12-26, branch
`camera-island` from main at 91220be, PR #719, a draft).** Noah, 2026-12-26, of a mockup: "I think we should offer it on iPhones with Dynamic Island,
but both in portrait and landscape as you demoed, as long as that's doable. The style to start should have the same exact settings as
Duo, so it should default to Mac battery, but have the same stuff that we currently support. […] We don't have to do it for a notch.
Nothing in full screen as we decided. The same settings group […]. Unless there's something that would conflict, like an item already
on the Dynamic Island. If that's the case, then I would remove the swipes."

- **Where the island is: iOS says it.** From iOS 27.1 on `reservedRegions(kind: .occlusion)` gives it on every iPhone that has one
  (Apple's words for the kind: "an element, such as the Dynamic Island, a camera, or window controls"), its margins said apart. Runs of
  Sill on the agents' iPhone 17 simulator had logged it already: (127, 0, 148×62), margins 14 above and 11.3 on the other
  sides, so an island of 125.3×36.7 pt, **14 from the top** (the mockup's reckoning; MockHardware's 11 is right for the 59 pt phones
  and wrong for this one: mended). No table by model: the iPhone 18 Pro's island is smaller, this Mac holds no figure for it, and a
  table can only be wrong where iOS cannot. `CameraIsland.read` takes a region for an island by its shape and its gap from the
  edge; a notch, an iPad, the Duo and a phone before iOS 27.1 have none: nothing drawn, no group in Settings.
- **It grows** for a timer, music, a call, and iOS reports the grown one ("expands into the Dynamic Island for Live Activities", an
  Apple engineer on the forums, thread 848203). `CameraIsland.now` keeps the shortest measure seen, at rest, across launches
  (`SillIslandAtRest`, with the iPhone's model), so the style stays and iOS covers it. First opened ever with something on
  the island, Sill draws nothing until it has seen it at rest once.
- **Upright** the style is in the band above the picture, 20 pt each side of the island: iOS's clock and signs show there while Sill
  streams (the status bar is hidden in Full Screen alone; the harness hides it), 23 pt and more away. No percent (no room). **Sideways**
  it fills the strip beside the controls, up and down from the island, the percent under it. iOS's own green and orange dots are
  inside the island on these iPhones, where Sill draws nothing.
- **Swipes.** None upright: that band is iOS's (its pulls from the top, the island's touches). Sideways above and below the
  island, 40 pt clear of it and above the home bar: iOS has no gesture at the screen's left and right edges, Full Screen's swipe in is
  there only while the controls are hidden, and the picture starts past the strip. None at all while an app has something on
  the island. VoiceOver's element is adjustable in both, as on the Duo.
- **The start is Mac Battery, on the Duo too** (`CameraCorner.defaultStyle`; Dots, `fallback`, with a Mac that has no battery or does
  not say). It was Dots since 2026-12-20, never confirmed by Noah. A choice already made stays.
- **The drawing is the Duo's**, layer for layer; a lying island is drawn standing and turned a quarter turn. The Dots' grid is laid out
  from the island's middle there, so both sides are alike and no dot is cut (the mockup's was cut at the right).
- **Battery.** The Duo's rules unchanged: Core Animation in the render server, 20 to 30 a second alone, none in the background, under
  a panel, in Low Power Mode, with Reduce Motion, in Full Screen; None and Mac Battery never move. But that band is unlit black on an
  iPhone today.

**Verified.** The rules: `Tests/checks/camera-corner` (2585 cases) and `settings-menus` (439); every changed file type-checks in Debug and
Release; the drawing itself, compiled from the app's file and drawn off screen for three sizes of screen upright and both turns.
**Not verified** (queued, next/camera-island in the hand-off folder): the app's builds, the mutants, photos in the simulator, what iOS
reports on a turned iPhone, the app's CPU time by style. On no simulator: the island grown by another app, and any real iPhone.

Photographed for the first time on 2026-12-26 (fd9762bce, 36 on the iPhone, 28 on the Duo beside main): every style upright and on
its side as the mockup, on the simulator's own screen too. iOS's word as it turns: top, for a moment nothing, then leading or trailing, the
same island turned (14.0 from the edge, 125.3×36.7, depth 62), so the rules' guess holds. One fault: Settings' row showed four of its
five styles on an iPhone held upright, and the one in use, the Mac Battery, is the fifth. The row starts with the one in use in sight now.
