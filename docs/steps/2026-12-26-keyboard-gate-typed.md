**The keyboard's gate knows typed text again (2026-12-26, branch `keyboard-gate-typed` from main at 8ac07f8).**

`Scripts/keyboard-check/live.py`, part `held`, replays what a device sent before #534's wait was mended: a held P that arrives as text, once,
instead of as a key that repeats. It knew text by key 0. Since typed text goes out on its characters' own keys (#258, 2026-12-15) that P is
key 35, so the gate took it for a key that did not repeat, and five of its 43 verdicts failed: the "before" ones of Automatic (two), Caps Lock as
Hyper (one) and the device's own Caps Lock (two). The app was right all along; every "after" verdict passed.

Now a key the device pressed is told by the line that follows it in the host's log ("key 35 repeats after …"), which typed text never has.
Only the test changed: nothing of the app or of Sill for Mac.

Verified: see the pull request. Nothing here is for Noah to try.
