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
- `SettingsPageHeader`: the way back and Done on one line, the name on its own, 12 pt clear (`SettingsPane.titleGap`).
- `iOSClient/SettingsLook.swift` (pure): the look of the first screen and of a page's header, `standard` the one Sill has; the
  test build's until Noah picks; `a`, `b` and `c` behind DEBUG `-SillSettingsLook`. When he has, the others go.
- `iOSClient/SettingsHarness.swift` (DEBUG) and `-SillSettingsGo`, `-SillSettingsToggleAt`, `-SillSettingsRulers`: Settings'
  moves at set times, so a still photo catches them (docs/BUILD-AND-RUN.md).

First commit: the patch fixes-071-ios left for this file's next holder (`HostSettingsPanel.patch`: a typed name kept as its
row goes, two footnotes true while Bring Windows to the Desktop is on, no back swipe under a sheet), applied as it was.
