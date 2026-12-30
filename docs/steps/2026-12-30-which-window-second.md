**An app's second window comes forward when it is tapped, with Fill the Desktop on (2026-12-30, branch `which-window-second` from main at 6861903).**
Found by reading. Fill the Desktop gives every window it brings the same frame, the Desktop's usable area. Nothing public goes from a
window's number to its Accessibility element, so `WindowSizer.appWindows` matched each window to the first of its app's with its frame:
two windows that both fill the Desktop were both the front one. A tap on the one behind raised the one in front again, and the log
said "brought forward". The same for Full Screen of a window on another display, and for Open Apps on the Virtual Desktop.

Now each window is matched to its own, one to one: by the frame, then the title, then the order, front to back (`DesktopBring.own`
over `WindowPairs.match`). A window listed with none left for it, where Accessibility has a single one at its frame, is a layer of
that window or the window under one: it gets that window, as before, so nothing that could be brought before cannot be now. A window
in the Dock still says the frame it had on screen, so those are matched last.

`WindowPairs.swift` is the same file, byte for byte, as on branch `vd-twin-windows` (the Virtual Desktop's way out had the same fault):
the two merge in either order. A change to one is made in both until then.

What it costs: two more questions to the app for each of its windows (its title, and whether it is in the Dock), off the main thread,
only when a window is picked or an opened app is waited for.

Verified: `desktop-pick` (three tap sequences over a stand-in app; with the match as it was, 8 of its checks fail and 5 taps of 8
bring the wrong window), `full-screen-where`, `vd-apps`, `own-app`, `repo-rules`; AppWindows.swift and DesktopBring.swift type-check in
the whole module. Not verified: on a Mac with real windows. Two windows with one frame AND one title go by the order alone: both lists
come front to back, which is what macOS gives today and Apple does not promise.

For Noah: two Safari windows on different pages, Fill the Desktop on, tap one thumbnail and then the other: each tap brings its own.
