**A window in full screen on the Virtual Desktop is in full screen again when the Virtual Desktop comes back (2026-12-25, branch `fs-bring-full` from main at 0507ec4).**

Noah, 2026-12-25: "the only thing is Slay the Spire for some reason came out of full screen. So I'm not sure why that happened."

- **The cause is Sill's own, and it was before the picks he made.** His iPhone went away with the game showing in full screen
  on the Virtual Desktop (02:53:50); after its 5 s the Virtual Desktop went (02:53:57), and Sill takes each window that shows
  there out of full screen first, to move it (`DesktopWindowLedger.moveOut`, phase 2b). It kept the window's place, not that it
  was in full screen, so at 02:54:54 "5 windows back in their places" had the game back as an ordinary window. The two later
  lines "… is on the Virtual Desktop already; brought forward …, filling it" (02:56:38, 02:57:10) filled a window that had been
  ordinary for minutes; they took nothing out of full screen.
- **His log has it both ways.** Only a window that shows is asked out; one in a full-screen Space that does not show is left
  to macOS, which kept it in full screen each time.

  | The Virtual Desktop went | What showed on it | Moved | When it was back |
  | --- | --- | --- | --- |
  | 02:47:29 | the desktop | 1 | the game and Steam in full screen still |
  | 02:48:07 | the desktop | 1 | both in full screen still (02:49:05, 02:49:21) |
  | 02:53:57 | the game in full screen | 2 | the game ordinary (02:56:34), Steam in full screen still (02:56:31) |
  | 02:58:04 | Steam in full screen | 2 | Steam ordinary (03:00:22), the game in full screen still (03:00:04) |

- **The mend.** The book keeps that a window was in full screen (`Entry.fullScreen`); as the Virtual Desktop returns it is put
  in its place and asked into full screen again, after all the others, for its Space covers the desktop and Accessibility
  moves nothing on a desktop that does not show. One moved or resized on the Mac meanwhile is the person's, as before. One
  that says no stays an ordinary window in its place. The line: "Virtual Desktop: 5 windows back in their places, 1 in full
  screen again." On the Mac's own screen meanwhile it is an ordinary window, as before.
- **`full`, for #639.** That branch takes the full-screen windows out before it lists the others, so the move itself no longer
  sees it. `moveAllOut` is therefore told which they were. When the two meet in `moveVirtualDesktopWindowsOut`, keep #639's
  `let full = …` (the same line) and this branch's `full:` argument.
- **A second hole, found by reading, not seen in the log**: an app picked from the Apps list whose window is in full screen on
  the very Desktop shown was "there already", so it was brought forward and filled. Its thumbnail's pick already streamed it as it is;
  now the app's does too (`DesktopBring.choose`).

**Verified**: the pure checks `virtual-desktop` and `desktop-pick`, with the new rows. **Not verified**: nothing was built
(Noah was streaming from this Mac); no mutant was run; `vd-apps`' new rows were only parsed. Only a real Mac shows that an
app goes into full screen on a display made a moment before, and what the device sees of the slide.

**Known**: after such a return the Desktop shows the app in full screen, as it did when the device left. The Desktop button
then steps to the next display and does not go back to the desktop underneath: no device picked that app since (`DesktopReturn`). A
three-finger swipe, or a pick of a window on that desktop, goes there.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; `virtual-desktop` (135,172 checks),
`vd-apps` (128) and `desktop-pick` (182); the 12 new and changed mutants of `virtual-desktop`, all 80 of `vd-apps`, Q1 and Q2
of `desktop-pick`, every one caught; the loopback gates `desktop-check` bring (27 of 27) and apps (25 of 25), which move no
real window.
