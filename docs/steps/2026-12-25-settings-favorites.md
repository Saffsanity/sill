**Settings' Favorites: a list of the person's own on the first screen, a search menu to add from, Edit to rearrange and delete (2026-12-25, branch `settings-favorites` from `settings-two-pages` at 5fce9972f).**

It stacks on `settings-two-pages`: its pull request waits for that one. `settings-search` stacks on this.

Noah's words, the rule and what is where: docs/settings-pane-plan.md, "Favorites". He approved a mockup he tapped through (handoff
next/settings-book/mockup/index.html).

Where it is:
- `SettingsFavorites.swift` (pure): `SettingsMenus.Setting`, the 80 single settings with the names they are kept by; the list; the
  drag's sums; the words.
- `SettingsSearch.swift` (pure): the search rule and the everyday words, for this and for the search `settings-search` adds.
- `SettingsFavoritesView.swift`: the section, the handle, the menu, the search field.
- `HostSettingsPanel`: each of the groups' rows is now a getter of its own (`…Control`), found by `control(_:)`; its menu's group draws
  it through `one(_:)`, Favorites through `favoriteRow(_:)`. The groups, their notes and their order are as they were. Its words for a
  search are `title`, `choices`, `state` and `notes`, each from what the rows themselves use.

Found on the way:
- A row can be on the pane twice now, in its menu and in Favorites. What a change does beside its value (`onChange`) then runs twice;
  each of those only brings something up to date, so the second does nothing. Two rows kept something of their own and were given a
  view each: Name (its field's draft and focus, `NameRow`) and Unlock (whether a password is kept; the two tell each other).
- Game Controller's and Touch Controller's effect hung on their menu's card, not on the switch: from Favorites the switch would have
  moved and no controller been taken. It goes with the switch now.
- The pane keeps still everything in it that something else moves (`still`), so a `withAnimation` does nothing inside a page. What
  Favorites moves itself goes by `.animation(_:value:)`, each with the value it follows.
- The pane is laid out as though there were no keyboard (StreamScreen ignores the room it takes), so nothing of Settings moved for
  one. The menu's list and, while it is open, the first page's rows now end at the keyboard's top.
- The first page's rows may be laid out without a scroll view, where they fit. While favorites are added they always have one, so the
  page can follow; rows that scrolled already are not laid out anew for it, and stay where they were.
- A stored value (`@AppStorage`) comes back in a change of its own, so the list is also held as it was changed here
  (`changedFavorites`): a row let go is in its new place in the very change that takes it from under the finger.

Verified: settings-favorites (437, new), settings-menus (505), settings-look (917), settings-pane (640), full-rate (57 rules), tour, hdr,
text-field-keyboard, full-screen, thumbnail-hold, dictation-record, names and repo-rules pass. Every changed or new Swift file of the app
type-checks against the iOS 27.1 SDK, as Debug and as Release.

Not verified: the app was not built (Noah was testing on this Mac), so nothing of it has been seen: not the drag, a finger on the handle,
the page going along at its ends, the keyboard, the motions, VoiceOver, the largest type or right to left. The photo cases are written,
not taken: settings-favorites-duo.cases (54) and settings-favorites-ipad.cases (45). No mutant was run; the patterns of
settings-favorites' 52 and the three other checks' were matched by text, each found once.

**The drag did not follow the finger (2026-12-25, evening).** Noah, on his iPhone Duo: "when I tried to rearrange the favorites inside
settings, you have to move your finger a lot to just move an element up one or two levels. There's something wrong there, it doesn't
follow your finger."
- The page went along with a drag wherever the finger stood near its top or foot (88 and 48 pt), whichever way the finger was going, from
  the first point it moved. With the search field over the list the third favorite stands there on the cover as Settings opens; on the
  cover's side, most of the rows do. A finger that took one up had the
  page run down under it at up to 540 pt a second, and what it ran was added to the row's way, past its last place too. By the old sums
  a finger that rests 0.3 s, 34 pt over the foot, had to go 76 pt for the first place up, and 189 pt after a second; half a row, 22 pt,
  is right. Now the page waits until the finger has gone 8 pt on toward that end, and goes no further than the row's last place in sight.
- The finger's way is read in the rows' own space, so nothing the page scrolls can part the two.
- One height stood for every row and was learned only where Edit changed one: with large text it could stay at 44 pt. Each row's counts now.
- A second drag within 0.2 s of the first was lost, Done in that moment put the row back, and a second finger's lift dropped the row.
- The harness has a finger (`-SillSettingsGo '… finger <setting> <pt>'`): the handle's own code, and the console says how far the row is from it
  (settings-favorites-drag-duo.cases, settings-favorites-drag-ipad.cases). What UIKit does with a real finger it cannot show.
- Seen in the first photos of it and mended: with large text a row moved to the first place stood half under the heading (taken for 40 pt
  whatever the text size, measured now), and a line between two rows was missing where the carried one had been.
- Proved with the harness's finger, the page's old sums and the new (cover on its side, the row 13 pt over the page's foot, 1 pt up, a rest,
  88 pt up in two): old, the row up to 136 pt from the finger and not one place up; new, 0.0 pt and two places up. 0.0 in every case on the
  Duo (13), an iPad mini (2) and an iPhone (1), but where the finger goes past the list's end.

**Main merged in again, with native touch (2026-12-26).** Touch Mode's choices depend on the Mac since #682 (`TouchMode.choices(mac:)`), and its row, its
value, its choices and its note in words are written apart here. git settled only part of it: four places stayed as they were, and compile, so the row
would have offered Native Touch with a Mac that has none and Favorites and the search would have said Direct Touch beside it. All four ask the Mac now;
`rules.py` has a rule for it (mutants R4, R5).
Mended with it: a menu opened at one of its settings scrolled every page to that setting, by an identity that the setting's row in Favorites
has as well, so the first page moved along. The row in the menu has its own now (`Landing.Place`; check line, mutant F9; not seen on a device).
