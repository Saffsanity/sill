**Close, Minimize and a pick act on the window meant, not on another of the same title or place (2026-12-30, branch `which-window-buttons` from main at 6861903).**
Found by reading. Nothing public goes from a window's number to its Accessibility element, so `WindowSizer.axWindow` matched by the
title, else by the frame. Accessibility lists the windows of the desktops that show, and the ones in the Dock; a device's list also
has the ones on a desktop that does not show. For one of those the match took another window:
- of the same title ("New Tab", one folder in two Finder windows), wherever it was, without a look at its frame;
- of any title, where both fill the screen: with none of the title in Accessibility's list, the frame alone decided.
`press` (a device's window buttons) asks for the element before it brings that desktop forward, so Close closed the window that
showed. And of two on the screen with one title and one frame the front one was always taken, so a pick of the one behind raised it,
gave it the keys, or put it on Sill's own display.

Now (`WindowOwn`, over `WindowPairs`, one to one): the title alone where one window on the screen has it and one of Accessibility's.
Otherwise every window of the app on the screen gets its own, and the one meant is among them, or, if no screen shows it, is looked
for in what they leave. None rather than the wrong one: `press` then brings its desktop forward and asks again, as it did for a
window whose title nothing else had. One in the Dock is looked for among those in the Dock alone.

`WindowPairs.swift` is the same file, byte for byte, as on the branches `vd-twin-windows` and `which-window-second`.

Cost: one more look at the window server's list for each match (a pick, a button, a raise; no look comes by itself), and for windows
of one title the frame of each and whether it is in the Dock.

Verified: `window-own` (20,000 random apps on several desktops: never another window, every one on a screen found; the rule as it was
took another 14,191 times), `stage-release`, `own-app`, `full-screen-windows`, `repo-rules`, and `harness-lists` for the two harnesses
that compile WindowSizer.swift; WindowSizer.swift and AppWindows.swift type-check in the whole module. Not verified: a real Mac's
windows. Two on the screen with one title and one frame go by the order of the two lists, front to back in both.

Changed with it: a button for a native tab that is hidden behind another (a device's list up to 2 s old) is refused; it closed the
tab that shows.

For Noah: one folder in two Finder windows, one on the main display with an app in full screen over it, the other on a second
display (the Virtual Desktop does). Close the covered one from the device's list: that one closes.
