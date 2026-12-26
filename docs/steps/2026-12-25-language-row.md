**Settings in both apps have a Language row that opens the system's own language page for Sill (2026-12-25, branch `language-row` on `languages-1`, #701; pull request #709).**
Noah, 2026-12-25: "Settings get a Language row that opens the system's own language page for Sill? Suggested: yes - yes".

- **The rule** (`AppLanguage`, StreamProtocol; `Tests/checks/app-language`): a row only while Sill has more than one language,
  saying the one Sill is in, in its own name ("English", "日本語"). Read once a launch: iOS closes an app whose language
  changes, and on the Mac it changes at the next launch. No list of Sill's own: the system keeps the choice.
- **iPhone and iPad**: last on Settings › Look (`SettingsMenus.Row.language`), because Look is how Sill itself appears and
  Keyboard and Dictation would read as the language typed in; last, because it leaves Sill. Look's line on the first screen
  names it. A tap opens Sill's page in the Settings app (`UIApplication.openSettingsURLString`). Not on a Mac running the
  iPad app, where iOS's page is not.
- **Mac**: Settings › General, under the menu bar icon (`LanguageSection`), with a link to Language & Region.

Learned:
- iOS offers an app's Language only while the device has two languages set, or while the app's Info.plist has
  `UIPrefersShowingLanguageSettings`. Settings' own code in the iOS 27.1 simulator runtime has the key, beside
  `UISupportsDocumentBrowser`; Apple's Info.plist reference has no page for it. Both our plists have it, and the footnote also
  says the other way (a second language in Language & Region), so the row is right on an iOS that ignores the key.
- macOS has no documented link to Language & Region's list of apps, and the pane (`com.apple.Localization-Settings.extension`,
  macOS 27.3) names no part of itself to open at: its footnote says "under Applications … click +".

When it meets Favorites (#680) and search (#681): `Setting.language` in SettingsFavorites.swift with its row, its title
(`AppLanguage.title`), control, value (`AppLanguage.ofThisApp`) and note (`languageFooter`) in HostSettingsPanel's switches, and
its everyday words in SettingsSearch.swift: "english japanese translation locale region". Both checks count the settings.
