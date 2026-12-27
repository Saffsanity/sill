**No Unlock button over a Mac that is not locked (2026-12-26, branch `unlock-glitch` from main at 91220be).**

Noah, 2026-12-26: "every once in a while I'll use a build and the Touch ID button will come up. I like to put in my
password, but no password field showed up. And it wasn't a Mac OS. Lock screen".

The button is Unlock with Touch ID (or Face ID; `UnlockButton`), shown when the Mac's list says `locked` and `unlockTyping`.
The cause is on the Mac, and in main since the lock's first version: while a device is connected Sill asks macOS once a
second for the session dictionary, and counts an answer later than 0.5 s as a lock until it comes ("unknown counts as
locked"). The other witnesses (the console's user, the screen's lock state) said unlocked. His log has it nine times from
12-22 to 12-26, 2.1 to 9.4 s each (2 s of it the settle), on builds 3232, 3325, 3329 and 3785: "Locked: macOS did not say
within 0.5 s whether this Mac's screen is locked ... nothing else says it is." Each came while the Mac was so busy that
other work stalled for seconds too. During one, the list was a lock's, so the device offered to unlock the desktop it showed.

Now: `LockPolicy.lockSeen`, whether a witness says locked. The locked list leaves `unlockTyping` out without it, and goes
again the moment one does. So the button also goes at once when the Mac is unlocked, not 2 s later.

Nothing is let out or taken that was not: the reading, the gate, input and the settle are as they were, and the
Mac never typed a password in such a spell (`lockScreenUpNow` reads the screen's own state). What stays: during a spell the
windows still go, sound stops and the Desktop shows for those seconds, since a Mac that does not say must count as locked.
What it trades: at a real lock whose first sign is that macOS does not answer, the button waits for a witness to say so.

On the device: Settings' "turn on Let devices unlock this Mac" no longer shows at a locked Mac (`saysTurnOn`): the missing
`unlockTyping` would have brought it up for the same seconds.

Checks: `lock-policy` (every combination of the witnesses, the spell as logged, a real lock begun inside one), `unlock-policy`;
gate: `Scripts/lock-check/live.py OUT unanswered` (`SILL_TEST_LOCKED_FILE` holding 3).
