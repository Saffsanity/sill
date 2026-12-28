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

**Who sees what (2026-12-27).** Noah: "if an iPhone has a dynamic island, it should default to using the Mac battery. If the Mac doesn't
have a battery, then it should default to Dots", "if the phone doesn't support the Mac battery, like it's got a notch or something, then
obviously that would be none", and "A tester who never touched the setting has been seeing Mac battery or dots should still see Mac
battery or dots or anything else they had selected already."

| | Nothing chosen | Something chosen |
| --- | --- | --- |
| Dynamic Island, a Mac with a battery | Mac Battery | that |
| Dynamic Island, a Mac without one, or an older Mac that does not say | Dots | that (Dots for a chosen Mac Battery) |
| A notch, no island, an iPad, iOS before 27.1 | no style, no group in Settings, no page in the setup | the same |
| iPhone Duo, new | as with an island | that |
| iPhone Duo that streamed before this version | Dots, as it showed | that |

- **The last line is new.** Main's start on the Duo is Dots, so a Duo whose owner never chose would have changed to Mac Battery with the update.
  Now Dots is kept there as its choice, once, when the hinge is first known (`CameraCorner.sawDots`, `CameraCornerStart`,
  `SillCameraCornerSettled`). "Streamed before" is a saved Mac at launch, read before anything of Sill's is stored. A Duo that ran a
  test build with the new start showed Mac Battery and keeps it: it holds the first-time setup's key (`Sill.setup`, #724), which was in
  every test build with this branch since 2026-12-26's second. An iPhone's island had no style before, so nothing is kept for it.
- **Two mutants the check had missed** ("island: any thickness", "island: a circle taken for one"): everything it refused was at the edge or out of
  range by its gap as well. Now a thin bar, a thick one, a circle and a nearly square one stand exactly where an island is.
- None until somebody chooses (draft #749, closed) was tried between and is out. Kept of it: the counts below, and two photo cases
  (`up-start-older`, `up-chosen-nobattery`).

**What each moving style draws**, counted on 2026-12-26 from the app's own layers (CornerLayersView, cut from CameraCornerView.swift), drawn
off screen on a Mac by Core Animation's own renderer (CARenderer) 30 times a second for 10 s at the screen's 3 pixels a point, an
iPhone 17's island. Every one of the 300 moments differed from the one before, in each moving style; in the same style held still, none.

| Style | Animations at once, upright / sideways | Frames a second alone | Drawn again each frame, of its area | Pixels that change, of its area |
| --- | --- | --- | --- | --- |
| Dots | 8 / 17 | 30 | 89% / 54% | 11% / 6% |
| Ripples | 6 / 10 | 30 | 100% / 96% | 25% / 13% |
| Sun Rays | 40 / 40 | 30 | 93% / 90% | 0.4% / 2% |
| Mac Battery | 0 | 0; once at each new percent | | |
| None | 0 | 0 | | |

Its area is 165×70 pt upright, 3.3% of the screen, and 62×402 pt sideways, 7.1%. The app asks iOS for 30 a second, 20 at the least
(`CameraCorner.rest`), and goes along at up to 120 while the screen does so for something else, and a second after. **Not known:** power,
which only an iPhone says.
