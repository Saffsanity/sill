**Every animation at the screen's full rate, the styles round the Duo's camera too (2026-12-23, branch `full-rate-animations` from `settings-open` at 960947307, into `test-build-071`).**

Noah: "Every animation should support up to 120Hz yes", and "That should include the pill effects we worked on earlier this week
(battery, circles, dots, etc)". The whole of it: docs/full-rate-plan.md.

- `SettingsPace` made general: `FullRate` (one a window), `FullRatePolicy`, `FullRateAnimation` (SwiftUI's curves and
  `withAnimation` declared under their own names and watched, so nothing is written where an animation is used), `ScreenPace`.
  `SettingsRate` is gone; what Settings alone needs, nothing drawn anew under it, is `SettingsCovers` (SettingsPager.swift).
- The styles round the camera: at the full rate while the screen runs at it for anything else and a second after, 30 a second
  alone (15 before). `CameraCorner.alwaysFull` is Noah's to choose. The Mac Battery is still, as it was.
- The microphone's level and the pointer go along.
- `MoveCount` (DEBUG), `SettingsFrames` made general. The old arguments' new names: `-SillMoveFrames 1` (`-SillSettingsFrames`),
  `-SillFullRate 0` (`-SillSettingsRate`), `-SillFullRateBeat N` (`-SillSettingsBeat`). `settings-frames-duo.cases` is now
  `full-rate-duo.cases`.
- `Tests/checks/full-rate` (new): 42 cases and 28 rules on the app's text; 29 text mutants, 22 compiled ones. settings-look and
  camera-corner follow.

Learned: a `static func` in an extension of `Animation` with SwiftUI's own signature shadows it in the whole module; `View`'s
`.animation(_:value:)` cannot be shadowed so (its `some View` makes the call ambiguous). A mark of deprecation on a shadow, in a
copy of the app, has the compiler list every use of it: 85 curves and 52 `withAnimation`, as many as the text has.

Verified without a simulator: the iOS app typechecks in Debug and Release; the check's 42 cases, SwiftUI itself drawing in a
window that is never shown; the 29 text mutants. Not verified: every rate on a device, and what is in the plan's "Not known yet".

**CI's three failures (#622, 2026-12-23).** None was the app's. mac-ethernet did not compile (FramePace needs FrameCushion since
#611) and recording found the keyboard's development record naming Documents: both came with the base and were fixed in
7619cda23, cherry-picked here. full-rate's "SwiftUI asks its place until it stands still" counted looks, a fifth to three fifths
of which had to draw; a busy Mac wakes a resting run loop five times a second while SwiftUI keeps a moving one awake, so most
looks were the move's (`taskpolicy -b` on the built check failed every time). The drawn cases now go by the clock and by
what SwiftUI drew, and wait for rest instead of a fixed time; 24 runs at once at background priority pass. Found on the way:
"the default curve not watched" was a compiled mutant no case caught; `withAnimation` with no curve named must now be asked for
to its end.

In the third fixes test tree full-rate's mutants stopped after 4 s: three of the text ones were written into CameraChip.swift,
which `row-toggles` (#618) takes away. They go into UnlockChip.swift now, which both branches have; 29 of 29 caught there and here.
