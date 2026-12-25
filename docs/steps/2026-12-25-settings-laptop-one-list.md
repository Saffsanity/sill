**Settings in the iPhone Duo's laptop pose is one list over the whole screen (2026-12-25, branch `settings-laptop-one-list` from main at e3e0421).**

Noah, 2026-12-25: "I did see a bug in settings where when in laptop mode for some reason you have two lists, one on each
half that is independently scrollable instead of just one list that scrolls the entire screen. Can we fix that"

Why there were two. A rule written on purpose, not a slip: the pane's first commit (e153c32ec, 2026-11-18) kept every
part off the fold, so `SettingsPane.Layout` had an arrangement of its own for the laptop pose (`twoPages`): the Mac's rows
and Disconnect above the fold, this device's below, a scroll view each. When Noah asked for one column (2026-11-23,
eda0b7b17) the Duo's two folded poses were left as they were, and the plan's open decisions ask about the book pose alone
(decision 7), not whether this one should change too.

What changed. `twoPages` is gone, with `minPage` and `foldGap`, which only it used. The laptop pose's fold is none to keep
to: the pane is laid out there exactly as open flat upright, one scroll view from the header to Disconnect, the rows running
across the fold, Disconnect at the screen's foot. A menu's page is the same. As the two layouts are equal, bending the
display with Settings open lays nothing out anew. One scroll view where there were two; nothing new runs at rest.

Left alone: the book pose (a column on each page, each scrolling on its own: asked again, decision 7), open flat either
way, the cover, iPhones and iPads (one list already).

Verified: `settings-pane` (488 pass), with the rows that would have caught this: the laptop pose at its real size is one
scroll view for both parts, 0 to 951, and equal to open flat upright; a laptop band anywhere across the screen, and over
the grid, is not kept to. `settings-menus` (433 pass): the panel splits a screen's rows in two in the book pose alone, and one
column holds both. `settings-look` (755), `full-rate` (57), `text-field-keyboard`, `dictation-record` and `repo-rules`
pass. The panel was parsed, not type-checked. Every mutant's pattern in the two checks and in `settings-look`
still matches the source. New mutants, not run: settings-pane M57 (two lists again), M58 (the list ends at the fold), M59
(the fold kept to), settings-menus G18; M32 has a new pattern. Gone with the rule: M7 to M11, M33, M42 to M44.

Not verified: nothing was built and no photo taken (Noah was testing on the Mac). `Scripts/harness-photos/settings-pane-duo.cases`
has the laptop pose's photos, new ones among them (`laptop-long`, `-touch`, `-look`, `-rtl`, `-bent`). For Noah, on the Duo:
half open with the fold across, open Settings, scroll from the lower half and from the upper: one list moves.
