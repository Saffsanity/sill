**Full Screen from a device goes to the display the device is shown (2026-12-24, branch `fullscreen-shown` from test-build-071-fixes-4 at 5590de9a8).**

Noah, 2026-12-24, whole: "Also the "Fullscreen" toggle should fullscreen on the display that is being shown to the user, not
the display the window is currently on. Had a weird issue with that." Sill.log had it (0.7.1 (3214), 01:35): his iPhone Duo
showed the Virtual Desktop, Full Screen on Claude's thumbnail made its window full screen on his monitor, where it was;
picking it then streamed it by itself at the monitor's size and rate, and the Virtual Desktop went for want of a viewer.

**What it does.** While the Desktop shows (a screen's stop or the Virtual Desktop), Full Screen for a window on another
display moves it there first, as picking it there does (its own size, made to fit), then makes it full screen there and
brings it to the front. The device goes on showing that Desktop, at its size and rate. Out of full screen it stays on that
display. On the Virtual Desktop it goes back where it was as that goes; on one of the Mac's screens it stays, as if dragged
there. A window on that display already, one in full screen already (Exit Full Screen), or any while one window streams by
itself: the window's own button, where it is, as before.

- **Nothing half done.** An app that says it has no full screen is not moved. One not moved is not asked. One that refuses,
  or is not in full screen 3 s later (a sheet up), goes back where it was, and the command says "refused" (or "no answer").
- **The rule**: `FullScreenWhere` (pure); `AppReach.fullScreen` does it off the main thread; the coordinator's
  `fullScreenOnShown`, asked by `press`. No change of the wire.
- **Two devices**: the Mac shows every device one source, so the display shown is the asker's. Locked, off console: refused
  before it gets here, as every window button.
- **The windows under it.** As the Virtual Desktop goes, the windows under one in full screen were on no list, so they were
  left to macOS and their homes forgotten. The one in full screen is now asked out first, then all of them go
  (`VirtualDesktopApps.uncovered`).

**Why this branch and not #591's**: the button's code (`press`) is #591's, but the fix also stands on `AppReach` and the Dock's
windows, which other unmerged branches have; only test-build-071-fixes-4 has them together.

**Verified**: see pull request #639. **Only a real Mac shows**: macOS making a window full screen on a display
it was just moved to, the Virtual Desktop's Space following in the picture, a sheet's refusal, how long the slide takes.

**With `apps-open` (2026-12-24, #636 at 6a75ac63d)**, which changed the same function: merged in here, so the two pull requests no longer
conflict. `AppReach.bring` keeps its order there (forward first, where the window is on that Desktop already); bringing an app
forward is this branch's `forward(pid:)`, which Full Screen uses too. The test apps have both branches' words.
