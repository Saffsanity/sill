**Sill leaves windows that only reach over the edge of the Mac's screen where they are (2026-12-30, branch `window-over-the-edge` from main at 68619031d; #714, the second of its two findings).**
A window manager hides a window by moving it past the edge of the screen, a point of it still inside. Sill's display for a picked window
comes to stand right beside that edge, so each hidden window lies on it, over the picked one. `evictForeignWindows` took every window that
touched Sill's display for one an earlier run had left there and centred it on the Mac's screen; nothing kept where it had been. A
person's own window that hangs over the edge had the same done to it, with no window manager at all.

- `StageRelease.hangsOver` (pure): a window with a part of it on another display is that display's, and is not moved. One left on Sill's
  display by an earlier run, or put back there by macOS as the display came, has nothing on another, and is moved as before. No look
  at the windows before the display is made is needed (the triage's idea): a window hidden while Sill's display stands there would be missing
  from it, and that is the common case when a person switches workspaces.
- `VirtualStage.liftOver`: such a window can lie in front of the picked one, which then does not draw and loses its clicks. So, only when
  one does, the picked window is raised (nothing is activated), at its placement and at a covered click.
- Accessibility promises a raise only among an app's own windows. So the window list is read again for up to 0.3 s, and one that still lies in
  front is moved aside as before, but its place is kept, and it goes back once Sill's display has gone and the displays are at rest, unless
  someone moved it meanwhile. Not at Quit, which cannot wait.

Verified: `stage-release` (the report's frames on a 1512x982 MacBook, a window left by an earlier run, a monitor on the far side), the host
type-checks. Not verified: how macOS orders a raised window of an app that is not active on Sill's display, and what macOS and a window
manager do with a hidden window as Sill's display comes and goes (most of it lies on that display). Both need a real display. The log says
which happened: "did not come over a … window".

## stage-release's mutants could not run (2026-12-30, evening)

On main the list of stage-release's mutants is broken in two lines: the build with no mutant on leaves StageWait.swift out,
which the check needs, so nothing was judged; and "W12 another home without its displays" looks for a line by an indent it
no longer has. Both are mended in the draft that keeps the Virtual Desktop's windows (#853), and this branch takes the same
two lines, letter for letter, so the two merge without a word. After: stage-release every mutant caught (89 of 89).
