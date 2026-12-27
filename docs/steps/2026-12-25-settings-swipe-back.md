**The swipe back inside Settings works from a finger's own landing (2026-12-25, branch `settings-swipe-back` from main at e3e0421).**

Noah, 2026-12-25, on main: "Also, I'd like to be able to swipe from the left edge inside a menu in settings to get back to
the previous page".

Main already had that swipe (`SettingsBackSwipe`, 2026-12-21, docs/steps/2026-12-21-settings-menus.md), and the build he
was on holds it. It had only ever been photographed by moving the page itself (`-SillSettingsGo '… swipe 0.4'`); no
finger, real or synthesized, had tried it.

The likely fault, read from the code and not measured: as the pan asked whether to begin, the landing and the distance were
worked out from its `translation`. UIKit counts that from where a pan begins, 10 pt past the landing (measured in the touch
rig on 2026-11-12). So a finger at its usual speed showed less than the 8 pt `EdgeSwipe` judges at, and was refused; and a
landing read 10 pt further in than it was, so the 24 pt band was 14. Full screen's swipe in, which works on his devices,
listens to the touches themselves.

What it does now:
- `SettingsBackPan`, the swipe's own pan, tells `SettingsBackDrag` where the finger landed and each place it was at
  since, before UIKit decides. A stroke that is something else is given up at once.
- `SettingsBackDrag` (pure) has the decision, on full screen's rules as before: one finger within 24 pt of the leading
  edge (or the safe area there, where wider), no steeper than 45°; back past a third of the width, 80 pt at most, or with a
  flick; else the page springs back. A slant that reaches the pan's 10 pt with neither side at 8 is judged where it is.
- The rest is as it was: the page follows the finger, a page over a page goes back one, on the first screen nothing
  happens, Reduce Motion goes back without following, VoiceOver's escape goes back, the rows' press or scroll that began
  with the stroke ends. Nothing is drawn but while the finger moves.
- `SettingsBackSwipe` left HostSettingsPanel.swift for a file of its own, unchanged but for the above.
- A Debug build says each stroke it judged on the console: "settings: a swipe back begins: landed 3.2 pt …", "refused",
  and at the lift how far, how fast and what came of it.

Verified: settings-menus (540, 108 more than on main), settings-look (754; its one check of the swipe's stroke moved to settings-menus with
the code), full-rate, tour, text-field-keyboard and
repo-rules pass; the two new files typecheck against the iOS 27.1 SDK with full screen's rules; HostSettingsPanel.swift parses.

Built and photographed later that day: iOS Debug and Release without an error, every mutant of settings-menus (109) and settings-look
(104) caught, the page held back and let go in each of the Duo's poses. The harness's held finger reached every page of a stack at
once, which no finger does (a photo of All Figures let go showed three pages through one another): it is the page on top's alone now.

Not verified: no finger has tried it. If it still does not go back on a
device, the console's lines above say which rule refused it, or that no stroke came at all.

On an iPad with Stage Manager's recent apps shown, iPadOS has a gesture of its own at the left edge, as in every app with a
navigation; Settings does not ask it to wait.
