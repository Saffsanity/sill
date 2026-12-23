**Settings comes up whole: its ground with its rows, not after them (2026-12-23, branch `settings-open` from `test-build-071-fixes` at f0c379db, into `test-build-071`).**

Noah, on his iPhone Duo with the fixes test build: "The background loads in too slowly when accessing Settings."

What was seen (stills of the cover upright, the opening slowed twenty times: settings-look's own `cover-opening-1` and `-2`, taken
2026-12-22 at 095e3db3, whose code for this is the test build's): at the first frame the Mac's name, Done, every card and every
line of words stand in their places over the stream, its buttons and its keys showing through; the pane's dark ground is a sheet
whose top edge climbs from the bottom of the screen and reaches the top 0.35 s later. The controls (Quality, Resolution, Frame
Rate) start tiny and grow, and the cards slide 16 pt sideways into place. The pages of the menus do the same from the side, and
going back the page's words vanish at once and an empty ground slides off (settings-look's `cover-push-*`, `cover-back-*`).

Why: since #604 nothing inside Settings' screens is animated (`still`, SettingsPager.swift), so that UIKit's controls do not grow
into place. The pane came with `.move(edge: .bottom)`, which is laid out, and SwiftUI hands a laid-out move down to each view that
draws something, which goes there with its own animation: the rows, having none, at once; the ground, outside `still`, in 0.35 s.

What it does:
- `MovedWhole` (iOSClient/SettingsPager.swift): a geometry effect used with `ignoredByLayout()`. The pane, a page and the first
  screen under it are drawn aside and come to their place as one picture, laid out from the first frame where they come to rest,
  the ground under the status bar and beside the cover's camera too. The layout does not see the move, so nothing in the pane is
  laid out again at each frame. Reduce Motion's fade, the times (0.35 s up, 0.25 s down), VoiceOver and the keyboard are as they were.
- `SettingsPane.travel`: how far it comes, its height and the ground over it under the status bar.
- Checks: settings-look (four more, seven mutants, G1 to G7; it now reads StreamScreen.swift too) and settings-pane (one more, M32).
- `Scripts/harness-photos/settings-open-duo.cases`: each opening, closing and page as five stills of one launch.

Verified without a simulator: settings-look (732), settings-pane (489), settings-menus (410); the 23 mutants of the pager and of
the move all caught; the new modifier typechecks alone. The build and the photos: see the handoff's next/settings-open/PROGRESS.md
until they are written here.
