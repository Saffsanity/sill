**An app you opened from your device no longer takes the picture later, once you have moved on (2026-12-30, branch `launched-app-window` from main at 6861903).**
Found by reading, by three of the night's finders. A device opens an app (kind 7), and the app's first window then streams for it.
That wish had no end but the Mac's lock: another window picked did not end it, the last device's leaving did not, nor did time. So:
- a slow app tapped, then another window: the picture left that window when the app opened;
- a menu bar app, which shows no window: the picture jumped to it whenever it first showed one, hours later;
- the device gone meanwhile: the next one to connect had its picture taken.
And a window that showed while the picture was changing was never picked: the wish was ended before `select`, which refuses then
(known since 2026-09-23, docs/ipad-host-settings-plan.md).

**The mend.** `LaunchedApp` (pure, `Tests/checks/launched-app`), in place of the bundle ID alone:
- It ends with any pick made after it, with the last device leaving, with a launch macOS refused, and after 30 s, with one line in the
  log. 30 s is what an app waited for on the Desktop has had since it exists (`VirtualDesktopApps.Waits`).
- The Desktop asked for while nothing streams does not end it: a device asks for that by itself, and the Mac can't tell.
- A pick that waited out a restart, or a window coming out of the Dock, is judged by when it was made, not by when its turn comes.
- A window that shows during a change is kept, and the catalog's next poll (2 s at most) picks it. The poll looks only for that and for
  the end: for an app that has a window already, nothing changes in when it is picked.

**Decisions.** 30 s and not longer: one rule for both ways to open an app. The cost: an app that takes longer to its first window is no
longer shown by itself; its window is in the list. The wish is not tied to the device that made it while another stays connected.

**Not verified:** no app was opened on a Mac and no device was connected.
