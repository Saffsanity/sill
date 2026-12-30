**Windows leave the Virtual Desktop before it goes, and Sill's displays wait a moment for them at Quit (2026-12-30, branch `vd-windows-stay` from main at 68619031d).**
Found by reading (the night's hunt, bug-mac-windows 3 and verify-1). Sill moves the Virtual Desktop's windows off it through
Accessibility and removed the display in the same turn. The window server shows such a move only once the app commits it, a few to
tens of milliseconds later, and moves a window still on a display that goes itself: seen on 2026-11-12 with the picked window's
display, which waits since (`StageRelease`), as the change of Color does. The ordinary removal and Quit did not.

What a person saw: with the Virtual Desktop coming back, a window left on the Mac's screen, since it was no longer where Sill had put it
(`DesktopWindowLedger.back`: "moved on the Mac"). After Quit: a window at another place or size, and nothing left to put it right.

Now both wait until the window server lists every window sent off the display somewhere else: `StageRelease.leave`, a second at
most; at Quit `leaveForQuit`, 0.3 s at most for each of Sill's two displays, holding the main thread, inside HostShutdown's 3 s. The
decision that Quit cannot wait (2026-11-12) was about awaiting; Quit already holds for its goodbyes (0.1 s).

How often it was lost is not known, so the removal says it: "Virtual Desktop: its 3 windows had left it after 34 ms.", or how many
had not. Verified: `stage-release` with a stand-in window server (221 pairs of commit times: each loses a window in the old order,
none now), and the wiring as text. Not verified: a real Virtual Desktop (no agent makes one on this Mac).
