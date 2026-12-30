**The check of the Mac's own keys no longer depends on how fast the Mac is (2026-12-29, branch `mac-keys-wait` from main at 4bb0e6e).**
Main's run on GitHub failed in `mac-keys` (run 52447600846, first attempt): "not for a device removed meanwhile" and "Sill quits:
nothing more", and the same commit passed it at the next attempt. No app changes: only `Tests/checks/mac-keys/main.swift`.

The cause is the check's. The Mac sleeps a moment after it answers Sleep (50 ms in the check, 1 s in Sill), unless the device was
removed meanwhile. The check waited until it saw the answer, and only then removed the device; on a busy runner it looked more than
50 ms after the answer, the stand-in Mac was asleep already, and "nothing more" then found one sleep too many. Shown, not guessed:
main's check with its looks 0.1 s apart instead of 5 ms (nothing else changed) fails those two lines in 5 runs of 5, and four more
that would have come next: "answered before it sleeps", "nothing waits for the person to pick", and "no other key waits for it" twice.

What changed: whatever has to happen before something else is now made to, and no wait stands for it.
- `Rig.asSent` runs as an answer goes, before the hub does anything more: the device is removed there. The other device's key has its
  turn only when the sleep before it is over, one way or the other, so its answer says when to look.
- The stand-in's `slow` (a wait of 0.05 to 0.6 s) is gone: what was slow is now held until the check lets it go (`never`, `answer`),
  the list of shortcuts, a run, the sound output, the color picker and the disks too.
- A key that waits while others go on has 60 s for that part; that a wait ends is a second press, with 0.3 s.

Verified: 100 runs in a row, two at a time beside a film render, none failed; with the looks 0.1 s apart 5 of 5 pass (main's: none
of 5); all 221 mutants caught, in two runs (this Mac's disk filled up during the first), and the 20 of calls.py; repo-rules.

Not verified: a run on GitHub.
