**Two windows of one app that both fill the Virtual Desktop leave it and return as two (2026-12-30, branch `vd-twin-windows` from main at 68619031d).**
Found by reading (the night's hunt, bug-mac-windows 4). As the Virtual Desktop goes, each window on it is matched to the
Accessibility window that moves it. That was the first of its app's with the same frame (`WindowSizer.axWindow(pid:frame:)`), so of two
Safari windows that both fill it (Fill the Desktop is on by default) both got the front one: it was moved twice, the other never.
Brought there by a device, neither came back when the Virtual Desktop returned; opened there, one did not. The log said "moved 2 of 2".

`WindowPairs` (pure) matches an app's windows one to one: the frame has to agree; of several, the same title, then the nearest,
then front to back, the order both lists have. A window with a title chooses first: one without can be a shade laid over the real
one. A window in the Dock is left out, since it still says its old frame. Those just taken out of full screen are left out of the
second look, their Accessibility windows too. Each app is asked once now, not once a window.

Not changed here: the same first-of-its-frame match in `AppWindows.appWindows` (a tap on an app's second window brings the first,
bug-mac-windows 1) and in `WindowSizer.axWindow(titled:)` (verify-3). `WindowPairs.match` is made to serve both.

Verified: `window-pairs`, with the way out and back over a stand-in Mac and the old match beside it. Not verified: a real Virtual
Desktop (no agent makes one on this Mac).

Mended 2026-12-30 after GitHub's first run: two harnesses compile `WindowSizer.swift` by a list of their own
(`Scripts/menu-check/build.sh`'s close, `Scripts/restore-probe/run.sh`'s driver), and it now needs `WindowPairs.swift`.
Added to both lists; `Tests/checks/harness-lists` holds again (32 of 32). It had not been run on this Mac before the
push: the checks named for the branch were its own and own-app's.
