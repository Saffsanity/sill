**Around a Dynamic Island nothing until somebody chooses (2026-12-26 and 12-27, branch `island-default`, stacked on `camera-island`, PR #719's;
draft #749).** Noah, 2026-12-27: "The ring around the camera on dynamic island phones, if they don't set something up in the setup, then it
should just default to none, but that's their choice." It replaces his 2026-12-26 start there, Mac Battery. The first form of this
branch (280d970) had None only with a Mac that has no battery, where Dots stood in and moved for as long as the Mac streamed.

- **The rule** (`CameraCorner.start(island:)`, read by `shown(raw:battery:island:)`): nothing kept under `SillCameraCorner`: round an island
  None, whatever the Mac, with a battery, without one, or silent about it. The Duo's cover: Mac Battery (Noah, 2026-12-26), Dots with a Mac
  that has none, as it was. Every choice: as it was, None too.
- **"Never chose"** is no value at all under that key. The views read it as an optional now; before, the start stood in for a missing
  value, so a chosen Mac Battery and no choice looked the same. Two places write it, a swipe on the style and a tap on a tile in
  Settings (the setup's page is a third, draft #727), and what shows is never written back: so the rule cannot replace a choice. A value
  this build does not know (from a later one) counts as a choice and reads as Mac Battery, as before. `Tests/checks/full-rate/rules.py`
  holds the views to it.
- **After an update:** a tester of #719's builds who never touched the style had Mac Battery (or Dots) round the island. Now nothing.
  Somebody who swiped or tapped keeps what they picked.
- **The words under the tiles.** With None nothing is there to swipe, so they no longer say to: "Pick a style and Sill draws it around the
  Dynamic Island.", then the Mac Battery's sentence as before. The other version: "Nothing shows around the Dynamic Island until you pick a
  style." With a style there the words are as they were. The Duo's are unchanged, with None chosen too.
- **Mac Battery chosen by hand, then a Mac without a battery:** Dots, as on the Duo. A choice is left alone.
- **The first-time setup (draft #727)** started its camera page on Mac Battery and kept it when the page was confirmed. Mended where the two
  meet, on its branch `first-run-island`, which holds this one.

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
(`CameraCorner.rest`), so 72,000 to 108,000 frames an hour with nothing else moving, against none. While the screen runs at its full
rate for something else (a picture faster than 60, a finger, a move of Sill's) and a second after, the style goes along at up to 120: every one
of 120 a second differs too. In the simulator iOS was asked for the same numbers of animations (the console's `camera corner: 8 animations of dots at
30 a second`; Dots 8 and 17, Ripples 6 and Sun Rays 40 upright), and the app's own processor time was 0.3 to 0.4% of a core with every
style, None too. **Not known:** power. The screen kept awake for those frames may cost more than drawing them, and only an iPhone says it.

**Verified** (2026-12-27). `camera-corner` 2,677 checks and `full-rate`'s 40 rules on the app's text, `settings-menus`, `harness-photos`, `repo-rules`; the
changed app files type-check, Debug and Release. The counts above are of 12-26; the drawing has not changed. **Not verified:** the mutants
these lines touch and the photos of the new rule (queued for a quiet Mac), every pure check (GitHub's run), a Release build, a real
iPhone, power.
