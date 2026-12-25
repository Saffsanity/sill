**Four waits of the main thread for a service of macOS's now have a bound, or are gone (2026-12-25, branch `main-thread-waits` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (host findings 8, 10 and 12, Mac findings 5 and 14), all still in main.
One cause: Sill's main thread, on which every device's input runs, waited without a limit for something that asks macOS.
None was seen to hang; each is the class of the camera's hang of 2026-12-21, which was.

- A device's unlock waited for the lock's queue (`queue.sync`), which also asks for the console's user and the displays just
  as those change. Now half a second at most; no answer counts as no lock screen, so nothing is typed, with a line in the
  log. What became of a typed password, asked every quarter of a second, no longer holds the main thread at all.
- Sill asked the Mac's sound service for Sill Microphone at every launch, microphones off too, before anything was served.
  Now its first reading is on `sill.mic`; until it, Settings says what the files say (an installed one "hasn't started",
  which is true while that service hangs).
- Quit waited for the game controllers' queue; now a second at most, as for the files.
- Every change of the status, about one a second while a device streams, read five permissions; now the two the status
  shows. Removable volumes, the clipboard, System Audio Recording and the camera are read when the menu or Settings opens,
  each second on the Settings panes that show them, and when Sill comes to the front (back from System Settings), as before.

Verified: `main-watch` (the wiring, read as text) with its 11 new mutants, all caught; the seven changed files type-checked
with their modules. Not verified: a build and the unlock's own gate (heavy work waited for Noah's test); any of the hangs.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; the loopback gates of the unlock
(`lock-check` unlock 13 of 13, `security-check` unlock 10 of 10) and of the microphone (10 of 10); every mutant of
`main-watch`, 133 of 133.
