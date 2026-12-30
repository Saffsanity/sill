**Typing into a window whose app isn't in front no longer waits 0.6 s for the first letter (2026-12-30, branch `typing-first-letter` from main at 6861903).**
Found by reading. A click, a key or text for a window whose app is not the Mac's active one brings that app forward first and is held
until it is there (`raiseIfInteracting`, September). "There" was two things: the app is active, and the window under the input's
point is the app's. A key or text has no point, so the second was never true: every first letter waited out the whole 0.6 s, though
an app is in front after 50 to 200 ms (the function's own note), and was counted in `win.forwardLate` ("the app that streams did not
come to the front in time") when it had. All that was typed meanwhile waited behind it, from every device.

Now (`ForwardWait`) input that lands on no point waits for its app alone. That is what it does on Sill's own display since that
exists, where nothing covers a window and no point is asked for, and what a menu's press waits for (`focusForMenus`). A click is as
it was: its app in front, and its window under it. An app that does not come is still waited for, 0.6 s, and counted. The window is
made the app's key window before the wait, as before.

What it costs: nothing at rest. The wait's looks, every 20 ms, end sooner, and a key's no longer read the Mac's window list.

Verified: `forward-wait` (17 rules; 20,000 random activations: 133 ms on the average, where the rule as it was held every letter for
600; 8 mutants), `lost-input`'s scan (its one line of this function moved with the code), `repo-rules`; StreamCoordinator.swift
type-checks in the whole module. Not verified: on a Mac. A synthetic host brings no app forward.

For Noah (one minute): Virtual Display off, stream a TextEdit window, click another app on the Mac, then type a word on the device's
keyboard. The first letter shows about as fast as the next ones, and none is missing or lands in the other app.
