**A Mac named after a setting's word hides nothing from Settings' search (2026-12-28, branch `search-mac-name` from main at d46c44f).**

Noah, 2026-12-28, after hearing the wave's known defects: "Can you fix the issues in Wave 3 and Wave 4 that you described above after you
merge them?" This one is #681's own: "A Mac whose whole name is a word of a setting ("Desktop") still hides that word from the search."

**Cause.** The search leaves the Mac's name out of a setting's words, or typing "Noah" would list half of Settings. It found that name by
its letters, in sentences where it was already put in: with a Mac called "Desktop", "Virtual Desktop" lost its second word, was not found
by it, and was not marked. No rule about letters can tell the two apart ("Paste on Desktop", "Bring Windows to the Desktop").

**What changed.** The panel knows where it puts the name. For the search it asks the same functions the rows draw with, on a copy of itself
whose Mac's name stands between two marks, characters of Unicode's private use (`HostSettingsPanel.entries`, `SettingsSearch.naming`).
What stands between the marks is the Mac's name and nothing else is; they are taken out before anything is drawn or read aloud
(`SettingsSearch.shown`). It holds in any language, since it goes by the place and not by the words around it. Two sentences took the name
from elsewhere, the recording's and the microphone's (which StreamClient writes): both take the panel's now. Nothing goes by letters any more.

Also: a stop in the Mac's name ("Mac Jr.") no longer ends a note's sentence.

**Verified, not verified:** the pull request's description, and `Tests/checks/settings-favorites`.
