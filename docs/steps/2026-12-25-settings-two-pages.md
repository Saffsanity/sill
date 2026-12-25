**Settings on two pages side by side, sliding on as menus open, on the Duo's inner screen on its side and iPads on their side (2026-12-25, branch `settings-two-pages` from main at 91f081a).**

Noah's words, the rule and what stands where: docs/settings-pane-plan.md, "Two pages". He approved a mockup he tapped through
(handoff next/settings-book/mockup/index.html), with the gray bar over the middle taken out.

What it does: half open like a book, open flat on its side, and on an iPad on its side (any window wider than tall and at least 800
by 560 pt), Settings starts with the important settings on the left and the list of menus on the right. Opening a menu slides both
on by a page: the list goes to the left, the open menu marked in it, and the menu comes in on the right with all its rows. Another
menu tapped in the list takes the right page at once. Connection Test and All Figures go one page further each. Going back is the
same the other way. Everywhere else Settings is one list, as it was.

Where it is:
- `SettingsPane.sideBySide` and `Layout` (`twoColumns`: around the book pose's fold, or two halves; `turn`, `stands`).
- `SettingsMenus.Leaf`, `leaves`, `rows(_:_:)`, `back`, `backHint`: what each page holds and what the way back says.
- `SettingsBook.swift` (new): the row of pages, `Turned` (the slide), `OpenRow` (the marked row).
- `HostSettingsPanel`: `pages`, `book`, `leafPage`, `leafHeader`. A menu opened from the list beside it changes without a motion.

Found on the way:
- The slide is one change, not two: a page is laid out where it comes to rest in the very change that opens the menu, unanimated, and
  one number per page, how far the row has come, is animated from the old level to the new. So a page takes touches where it is
  about to be, and none of its controls is ever moved by SwiftUI itself.
- What a finger drew is kept with the level it was drawn at, so it is nothing in the change that goes back, and the pages go on
  from under the finger.
- Recording's Stop was in the header over both pages: it stands on the left page now, whichever that is.
- Test Again can be tapped beside All Figures, which has nothing to show while a test runs: it goes back a page as it starts.
- A file of the app can be type-checked alone against the others in two seconds, nothing built (the compiler's own `-typecheck` with
  one primary file, StreamProtocol's and SillAudio's sources beside it).

Built and photographed on 2026-12-25 (iOS Debug and Release; the agents' Duo on iOS 27.1). What the first photos showed, and mended:
- The list of menus began half-way down its page: its header's room was taken with `hidden()`, which grew to half the page. It is
  drawn clear (`opacity(0)`) and the header is as tall as its lines (`fixedSize`).
- Right to left, the list of menus was off the screen and the pages came from the wrong side: SwiftUI turns an offset and a
  geometry effect round itself, so what turned them again here (and in `Standing`) is out. The chevrons point the way the pages go.
- The way back came in over the Mac's name while it still stood there: it waits 0.14 s, when
  the name has gone, and is gone in 0.1 s on the way back. `-SillSlowMotion` does not slow this fade (it has an animation of
  its own), so a slowed photo early in the slide still shows the one over the other; at full speed the page is 40 % on without it.

Verified: settings-pane (640), settings-menus (504), settings-look (919), full-rate (57 rules) and repo-rules pass. The numbers of
the photos and mutants after the fixes are in the pull request.

Not verified: a finger, the rate the slide runs at, VoiceOver: a simulator's stills show none of them.

Not done here: the laptop pose as one list (branch `settings-laptop-one-list`), the swipe from the finger's own landing (branch
`settings-swipe-back`).
