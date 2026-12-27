# `menus`

**Checks:** kinds 24, 25 and 27 and MacMenu.swift's JSON (a fetch's title); the Mac's shortcuts as it draws them (modifiers, special and function keys, glyphs); items, ids and paths; the 1 s cache, only under the title it was read under, and the wait after an app is brought forward; the title shown; the request rates; a request's deadline from its device's wait; the submenus a version has read at their places (one tree per version); the press decision (only a leaf whose title now is the one shown); the refusals' words and the log's path; where System Settings keeps Accessibility on each macOS (`AccessibilityPlace`: Accessibility up to macOS 26, Device Control and Data Access on 27.0 to 27.2, System & App Protection Override from 27.3) and what the note and Settings › Permissions say of it

**Compiles:** `Sources/SillHost/AccessibilityPlace.swift`, `MenuFormat.swift` and `MenuPolicy.swift` with `Sources/StreamProtocol` (`build.sh`, `-package-name sill`)
