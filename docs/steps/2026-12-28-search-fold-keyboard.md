**The search in Settings through a fold: the keyboard stays, and no menu's page lies over it (2026-12-28, branch `search-fold-keyboard` from main at d46c44f).**

Noah, 2026-12-28, after hearing the wave's known defects: "Can you fix the issues in Wave 3 and Wave 4 that you described above after you
merge them?" He had heard: "Search loses the keyboard when the Duo is folded (#681)."

**What was found.** That defect was mended in #681 itself before it merged (60a99e603, 2026-12-25): one list and two pages have a search field
each, so the focus went with the old one, and the panel gives it to the new one. The list he heard was made from the older note. Read again
for what is left of it, the code has two ways the search is still lost:
- **A menu open beside the search.** Two pages: a menu on the right, the search on the left with something typed. Folded to one list, the
  menu's page lies over the first page, so the keyboard was up for a field nobody could see, over a page it was not for.
- **Two layouts in a row.** The keyboard was given back only if the field had it as the new layout was made. A fold can lay Settings out
  more than once (flat, half open, closed), and the second can come before the new field has the keyboard: then it was gone for good.

**What changed.**
- `SettingsSearch.Keyboard`, a rule of its own: the next layout's field gets the keyboard if the last one has it or lost it within a second,
  and not if the person put it away by opening a menu.
- Two pages that become one list while the search has the keyboard go to the first page, with no motion of its own
  (`HostSettingsPanel.uncoverSearch`): what is typed and what it found are there. A Connection Test that runs there stops, as going back
  from it does. Without the keyboard in the search, a fold keeps the open menu, as before.
- A Debug build says on the console when the search gets or loses the keyboard.

Both were found by reading, not seen on a device. Photo cases, not taken yet: the last four of settings-search-duo.cases, two of them with
the simulator's own hinge.

**Verified, not verified:** the pull request's description, and `Tests/checks/settings-favorites`.
