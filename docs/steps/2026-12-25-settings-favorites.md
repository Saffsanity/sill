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
