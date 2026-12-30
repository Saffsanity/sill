**A device that connects just as the Mac stops its window sees that window, not an empty picture (2026-12-30, branch `device-back-in-time` from main at 6861903).**
Found by reading, by two of the night's finders. The last device leaves, and the window it watched is stopped: its capture ends, and with
Virtual Display on it goes home first, which can take a second or two. A device that connects meanwhile reads in its first list that the
window streams, so it asks for nothing (`resumeSource` is spent on it). The next list says that nothing streams while the window is still
listed, which `DiscoveryPolicy.autoDesktop` leaves alone. Nothing asked again: an empty picture until a tap.

A second way in had the same hole: a device that left during a switch has the stream stopped once that is over, in a task of its own,
which did not count the devices again.

**The mend.** One function for both, `stopForNobody`: it counts the devices before it stops anything (one that came in time is served by
what streams still), and after the stop. One connected by then: the window streams again for it (`SourceChange.streamsAgain`, pure,
`Tests/checks/source-change`), after a fresh look at the windows, with its own words in the log. The Desktop is left to the device, which
asks for that by itself.

**Decisions.** The Mac mends it, not the device: 0.8.0 for iPhone and iPad is with Apple, and older devices have it too.

**Not verified:** how often it happens, and nothing on a real Mac: a test host cannot stream a window.

## The screenless-lock check read the old lines (2026-12-30, afternoon)

`Tests/checks/screenless-lock` reads StreamCoordinator.swift as text, and one of its cases looked for the line this branch moved
into `stopForNobody` (the last device's leaving: only the release's rule is asked of Sill's display). So that check failed on this
branch (57 checks, 1 failed), and one of its mutants could no longer be applied. Nobody had run it here: it is neither this
fix's own check nor a cross-cutting one, and GitHub's run was still waiting. Found by a scan of every draft's mutants for text
that is gone from its branch.

The case now reads both places: the count's change calls `stopForNobody`, and `stopForNobody` asks the release's rule alone. The
mutant is aimed at the new line, and a second one takes the call away. What the code does for Sill's display is as before: with
no device left the release's rule is asked, and with one that came meanwhile nothing is released.

After: screenless-lock 57 checks, 30 of 30 mutants caught.
