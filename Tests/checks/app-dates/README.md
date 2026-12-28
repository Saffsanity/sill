# `app-dates`

**Checks:** the Mac's side of the Apps list's sorts by date (kind 63; `AppDatesReader`, `AppUseRecord`): Last Used is the newer of macOS's own date and Sill's, now for the app in front, none for an app with neither, never later than now; Last Updated is the change time of the app's Info.plist (not its modification date, which its maker sets), inside the wrapped app for an iPhone app, the folder's for an app with none, and which apps are part of macOS; an answer sent again within 2 seconds; and what Sill keeps: the newest time of each app, 400 at most, nothing stored that is no date or still to come, written at most every 5 minutes and as Sill quits

**Compiles:** `AppDates`, `KeyLegends`, `MacBattery`, `StreamMessage` and `Switcher` of `Sources/StreamProtocol/`, and `Sources/SillHost/AppDatesReader.swift` (`module.txt`, `-package-name sill`), with `main.swift`
