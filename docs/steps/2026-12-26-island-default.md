**Around a Dynamic Island nothing until somebody chooses, with a Mac that has no battery (2026-12-26, branch `island-default`, stacked on
`camera-island`, PR #719's; draft #749, waits for Noah's yes).** Three reviews of #719 found the same: the start there is Mac Battery, and with
a Mac mini, an iMac or a Mac Studio that cannot show, so Dots does, which moves for as long as a Mac streams, in a band that is unlit
today. Noah's rule (2026-12-23): the full work only while something needs it. So None there until its cost on a real iPhone is known.

- **The rule** (`CameraCorner.shown(raw:battery:island:)`): round an island, nothing kept under `SillCameraCorner`, and no battery from the Mac:
  None. A Mac with a battery: Mac Battery, as decided. The Duo's cover and every choice: as they were.
- **"Never chose"** is no value at all under that key. The views read it as an optional now; before, the start stood in for a missing
  value, so a chosen Mac Battery and no choice looked the same. Two places write it, a swipe on the style and a tap on a tile in
  Settings, and what shows is never written back: so the rule cannot replace a choice. A value this build does not know (from a
  later one) counts as a choice and reads as the start, as before. `Tests/checks/full-rate/rules.py` holds the views to it.
- **A Mac that does not say** (Sill for Mac from before 2026-12-20, and the moment before the first window list) is taken as one without a
  battery. The request named only a Mac that reports none; Dots would move just as long with the others.
- **Mac Battery chosen by hand, then a Mac without a battery:** Dots, as on the Duo. The request left choices alone. Noah's to say.
- **The first-time setup (draft #727) meets this:** its camera page starts on Mac Battery and keeps it when the page is confirmed, which is a
  choice. A new user who goes past it has chosen, and a Mac mini shows Dots. Either Dots there becomes None too, or the setup keeps
  only a tile that was tapped. Not changed here.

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

**Verified.** `camera-corner` 2,672 checks and the 20 of its 226 mutants this touches; `full-rate`'s 40 rules on the app's text and their 49 mutants;
`harness-photos`, `repo-rules`; the app's Debug build. Photos of 91d3a47ef, all looked at: eight on the iPhone 17 simulator (nothing
round the island with no battery or an older Mac, the ring with one, None marked in Settings, Dots for a chosen Mac Battery), three on the
Duo beside #719 (two the same to the pixel, the third Dots at another moment). **Not verified:** every pure check (GitHub's run), a Release build, a
real iPhone, power.
