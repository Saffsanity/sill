**A search in Settings that finds the settings themselves, with their switches, over the list of menus (2026-12-25, branch `settings-search` from `settings-favorites`).**

It stacks on `settings-favorites`, which stacks on `settings-two-pages`: its pull request waits for both.

Noah's words, the rule and what is where: docs/settings-pane-plan.md, "The search". The place is the mockup's; he has not confirmed it.

Where it is:
- `SettingsSearchView.swift`: `SettingsFound`, what is found; `SettingsSearchKept`, what was found last; the field and the marks, moved
  here from Favorites' file; `RowName`.
- `HostSettingsPanel`: `searchField`, `results`, `foundRow`; `sought`, what is typed, outlives a menu's opening and not Settings'.
- `SettingsSearch` (the rule) is as `settings-favorites` has it.
- `AppIconPicker(oneRow:)`: every icon in one row, without the categories.

Decided on the way:
- What was typed is marked in a row's own name, so a row's name is a `RowName`, which is a plain `Text` anywhere else.
- What is found has a scroll place of its own (`foundPlace`), so the list of menus is where it was left once the search is cleared.
- In the laptop pose, which still has two pages one over the other here, the search and what it finds are on the upper page: the
  keyboard covers the lower one. The branch `settings-laptop-one-list` makes that pose one list, and the search goes under its header.
- Esc clears what is typed while the field has the keyboard, then closes Settings, as before. Done and ⌘. close Settings.

Verified: settings-favorites (446), settings-menus (506), settings-look (917) and app-icon (369) pass. The changed files type-check
against the iOS 27.1 SDK, as Debug and as Release.

Not verified: the app was not built, so nothing of it has been seen: not the field over the pages as they slide, a finger, the
keyboard, VoiceOver, the largest type or right to left. The photo cases are written, not taken: settings-search-duo.cases and
settings-search-ipad.cases. No mutant was run; their patterns were matched by text, each found once.

**After the review (2026-12-25, evening).**
- A Mac with a short name hid settings: its name was taken out of every title as letters ("M" out of "Mute"). Now only where it stands as a
  name (`SettingsSearch.names`). A Mac whose whole name is a setting's word ("Desktop") still hides that word.
- The search lost its keyboard on a turn or fold between one list and two pages: the two are different views (`pages`), so the field is made
  anew and the old one takes the focus with it. HostSettingsPanel notes whether it had it as the new layout is made and asks again once the
  old field is gone. Cases `turn-one-list-search` and `turn-back-search` in settings-search-duo.cases.
- settings-favorites merged again: the drag that follows the finger, and an iPad's floating keyboard.
