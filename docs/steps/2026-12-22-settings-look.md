**Settings' menus after Noah's try on the cover: the place kept, names with room, a page that moves whole; three looks to pick from (2026-12-22, branch `settings-look` from `test-build-071` at 2eb9748, #604).**

Noah, trying "Settings on the cover" on his iPhone Duo: "Fail. Look is cluttered and looks worse than the old UI. When
entering menus, text size shifts and it looks unnatural. Another issue is in sub menus the titles are close to the return to
main settings button. Please fix! Also going backwards to main settings page doesnt remember your location from before when
it should."

What it does (docs/settings-pane-plan.md, "After his try on the cover", says it all):
- `iOSClient/SettingsPager.swift` draws Settings' two screens: the first stays under a menu's page, which slides over it from
  the trailing edge, whole, and comes back with a finger's swipe. Until now each was made anew at every move
  (`arranged(layout).id(page)`), so going back always landed at the top.
- `iOSClient/SettingsPlace.swift` (pure): `SettingsMotion`, and the place the first screen (and an open page) goes back to
  when it is laid out again, a turn, a fold, or Settings closed and opened: told by a row, not by a distance.
- `SettingsPageHeader`: the way back and Done on one line, the name on its own, 16 pt clear (`SettingsPane.titleGap`), on
  every screen (Noah, of the inner screen too: "Settings back button is still too close to the titles though").
- The menus "Sound, Camera and Microphone" and "Files and Photos" (Noah: "I want Sound, Camera and Microphone grouped please,
  leaving the other section as Files and Photos"): Share Camera moved to the first, between Send Audio and Share Microphone.
- `iOSClient/SettingsLook.swift` (pure): the look of the first screen and of a page's header, `standard` the one Sill has; the
  test build's until Noah picks; `a`, `b` and `c` behind DEBUG `-SillSettingsLook`. When he has, the others go.
- `iOSClient/SettingsHarness.swift` (DEBUG) and `-SillSettingsGo`, `-SillSettingsToggleAt`, `-SillSettingsRulers`: Settings'
  moves at set times, so a still photo catches them (docs/BUILD-AND-RUN.md).

First commit: the patch fixes-071-ios left for this file's next holder (`HostSettingsPanel.patch`: a typed name kept as its
row goes, two footnotes true while Bring Windows to the Desktop is on, no back swipe under a sheet), applied as it was.

What the cover showed, counted on photos of the old page (main at 43765e5) and of the menus as first built (908ff32), both
upright with the same mock Mac: the type is the same (17 pt names, 13 pt footnotes, 44 pt rows) and so are the first four
rows; the menus' screen has 12 lines of grey words where the old page had 9 (a second footnote under the card, a heading, two
or three lines under a menu's name), and four settings to change where the old page had six.

Verified without a simulator (2026-12-22, 04:20): both typechecks of the iOS app (Debug and Release) with no error; the checks
settings-look (728), settings-menus (377), settings-pane, recording, tour, full-screen, duo and repo-rules pass; every
mutant's pattern is found in its file. The mutants themselves, run-all and the photos were still queued.
