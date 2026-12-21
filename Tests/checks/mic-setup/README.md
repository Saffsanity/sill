# `mic-setup`

**Checks:** Sill Microphone's setup in Sill for Mac (`Sources/SillHost/MicrophoneSetup.swift`, docs/microphone-plan.md §3.2, §8; AGENT-RULES rule 16): its state from what is read (no plug-in anywhere: unavailable; inside Sill only, or removed but still loaded: missing; installed without its feed: not loaded; older than Sill's: old, still ready; the same or newer: set up), a bundle's build number (digits only, at most nine); every word (a line for each state but set up, each state's button, Remove while installed, the row in Settings › Permissions shown while the switch is on or it is installed and never when this Sill has none, "Installed" once loaded, the row's buttons, the menu's line, a failure with its detail cut to 200 characters, typographic quotes and ellipses only, the beta and "Nothing is recorded"); and the scripts macOS's administrator prompt runs: a shell word quoted so that `/bin/sh` gives it back byte for byte (quotes, `$`, backticks, backslashes), an AppleScript string that `osascript` gives back, a team ID (ten capitals and digits), the code requirement (the identifier, and with a team Apple's certificate for it), the install script (stops at the first failure; copies from the running Sill.app into a folder under /private/tmp only root can change, removed at the end; checks the copy's signature; then replaces, gives to root and restarts the sound, in that order; parses as sh) and what it refuses (a relative path, a non-app, a line break, a bad team), the remove script (that bundle alone), the restart, and the prompt that names Sill. The mutants change `MicrophoneSetup.swift` in one place each.

The feed checks cover the notification when Sill selects its own output. Only that
output can keep playing or resume. A missing or different output requires a reset.

The recovery cases bound engine restarts during repeated notifications and
verify the retry delays after failures and after a quiet minute.

The default input cases use a fake selection and readback. They cover
takeover, a preselected Sill input, manual overrides, delayed selection,
a missing device and recovery on restart. They leave the test Mac alone.

**Compiles:** `Sources/SillHost/MicrophoneSetup.swift` (Foundation only) with `main.swift`; runs `/bin/sh` and `osascript` only to echo strings back, never as root and never installing anything.
