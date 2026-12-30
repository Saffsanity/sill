**On the on-screen trackpad, a stroke that moves the pointer or scrolls no longer clicks as it lifts (2026-12-28, branch `trackpad-move-no-click` from main at cde2541, PR #813).**

Reported in a comment on #86 (2026-10-25: "I keep accidentally clicking when I'm moving the mouse on trackpad mode"), and seen on an
iPhone 13 with 0.7.0. #174 had covered the one-finger part, behind a switch that is off by default.

- **Why it clicked.** The pointer follows a finger past 2 pt (`trackSlop`), but the pad's taps were UIKit's own, and those still count a
  finger that went about 45 pt. The pan's delegate lets it recognize beside everything, so the pan did not fail them either. Measured with
  the touch rig on main (iOS 26.5): one finger going 5 to 44 pt clicked at its lift, from 46 pt it did not; two fingers scrolling 12 to
  40 pt right-clicked at theirs.
- **A press and hold clicked twice.** Held 0.6 s and lifted, the pad sent left down, left down, left up, left up: the hold's own button,
  and a tap's inside it. A slow stroke under 10 pt began that hold too, in the middle of the stroke.
- **The fix** (`StillTap`, TrackpadView.swift): a tap that fails as soon as one of its fingers is more than 6 pt from where it landed,
  coming back or not, for the one- and the two-finger tap. The press and hold allows the same 6 pt before it begins
  (`allowableMovement`), and a finger it took is no tap (`require(toFail:)`; no tap waits for it, as a finger that lifts sooner fails it in
  the same event: the click still goes out in the millisecond of the lift). Once held, a drag moves as far as it likes, as before.
- **6 pt** is the distance #174 chose by feel on an iPhone 16. It is under the 10 pt at which a pan begins, so a scroll is never a right
  click, and over the 2 pt at which the pointer follows, so a tap may still wobble. It has no switch: a click nobody made is a fault, not
  a preference.
- **Both of the pad's surfaces**: the on-screen trackpad, and Trackpad mode's pad over the picture. Direct Touch is as it was: its tap does
  not recognize beside its pan.
- **Checked** with the rig's new strokes (`RIG_ONLY=aim`, `compare.py --aim`), an iPhone 14 simulator, iOS 26.5: main at 9dc74e8 fails 16 of 32, this
  branch none, there and on main at cde2541.
- **Nothing else changed**: the rig's 77 other strokes on both surfaces, main against this branch: 65 the same; the other 12 differ only by
  the clicks that went, seven strokes of 20 to 40 pt that clicked at their lift and five presses and holds that clicked twice. So
  `compare.py` against a base from before this branch names those, by design. `compare.py --pad`: 55 of 55.
- **On glass**: the app built from this branch at cde2541 (Release, Xcode 27.2) on an iPhone 13, iOS 27.2.1, against Sill for Mac 0.7.1
  (4087): a few minutes of moving, tapping and scrolling on the trackpad, with no click nobody made and no tap missed at 6 pt.
- **Not tested**: the Touch Controller's small trackpad, the pad under Sill's own keyboard, and an iPad. The rig ran with Xcode 26.5, which
  lacks the iOS 27 SDK, on a copy without InputOverlay.swift's one iOS 27 property.
