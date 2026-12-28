# `window-session`

**Checks:** what a Sill window's session does when the window goes out of sight, or for good, while Sill runs on (issue #359: windows that were closed kept their sessions, and five came back at once when Sill for Mac opened): gone, it ends for good and dials nothing; hidden, it goes on for ten seconds, then ends and comes back with the window, unless Picture in Picture, Stay Connected in the Background a transfer of files or the microphone under its Live Activity keeps it, for as long as that lasts; a look that comes late because iOS had suspended Sill ends nothing; the time out of sight not counted against a reconnect; the reporter's evening as a model, beside what 0.7.0 did (five devices and five back, against one and one); and 20,000 random lives of a window against the invariants (never a session ended on screen, while kept or within the grace; never one forgotten)

**Compiles:** `iOSClient/WindowSessionPolicy.swift` (`module.txt`)
