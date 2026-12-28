**Settings' list comes to rest with the iPhone Duo's fold between two rows (2026-12-28, branch `settings-fold-rest` from main at d46c44fd0).**

Noah, 2026-12-28: "For settings on the fold when the duo is folded in portrait, let's go with B." B of three drawn for him: the one
list of #677 stays, and when a scroll ends it stops up to half a row further on or back, the fold line between two rows. iOS marks
40 pt at the fold and a row is 44 pt at least, so the two rows' edges stay in the curve (C, a gap the rows jump, was not chosen).

What was built. `SettingsFold` (pure): the fold line in the list, the places between two rows, and the nearest of them to where the
scroll would stop. `SettingsFoldRest`: a `ScrollTargetBehavior` on every list of the pane (`part`: the first screen, a menu's page, the
search's results), so the scroll view slows down to that place by itself and nothing moves after it has stopped. Cards, dividers, the
words under a card, notices, Connection Test's and the icons' categories say where they are (`FoldMark`), in the rows' own space, so
only a new layout tells anything, never a scroll. What says nothing (a heading, a button under the words) leaves a gap wider than
18 pt, whose ends are the places, not its middle.

Which poses. Half open and upright (laptop) alone. Half open like a book Settings is two pages with the fold between them: no row is
ever on it, so nothing changes there. Open flat, the cover and every other device: no row is asked and the scroll view's own place
stands. A list that ends at the keyboard does not hold the band, and is left alone too.

Decisions. No further than 88 pt by itself: a row up to 160 pt is never left on the fold, in the middle of a taller one the list stops
where it would. The top and the end stay reachable; within half a row of them a row can be on the fold. The scroll view asks when its
size or rows change as well: nothing moves then, so a switch turned never shifts the list. Bending the Duo and the places Settings
scrolls to itself (a menu opened at a setting, the place it was left at) are as they were until the next scroll. Reduce Motion: the
same, as it is the scroll's own slowing down. The pinned search field and Disconnect are not in the list and never on the fold.

Verified: `settings-fold` (new, 63 cases: three lists let go at every half point); `settings-look`, `settings-menus`,
`settings-pane`, `settings-favorites`, `full-rate`, `harness-photos`, `harness-lists` and `repo-rules` pass; the six changed Swift
files type-check as Debug and Release.

Not verified: no build, the 41 mutants and the ten photo cases (`Scripts/harness-photos/settings-fold-duo.cases`) not run (Noah was
streaming); no finger. To see on the Duo: whether a list stopped by a touch while it coasts, then let go without a drag, asks at all; if
iOS does not ask, it stays where it was stopped until the next scroll.
