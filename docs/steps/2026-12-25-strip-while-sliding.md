**A full-screen app's toolbar is no thumbnail while its Space slides away (2026-12-25, branch `strip-while-sliding` from main at 6f4f3c6).**
The rest of issue #456 (a window in the Mac's full screen shows a second, white thumbnail, and a tap on it can take the
window out of full screen). #591 fixed it for a Mac at rest. Found again by reading Sill's own log while every open bug
report was gone through (`~/Downloads/sill-handoff/next/open-bugs/TABLE.md`).

**What the log had (2026-12-24, build 3232, which had #591).** Google Chrome in full screen on the Virtual Desktop
(979 × 612 points at -979,-436): its window 7067 at (-979,-314,979×490), its toolbar's window 8021 at (-979,-436,979×158),
left out of the list since 01:54:33 ("Catalog: leaving out Google Chrome's window 8021 …"). Then:
- 01:55:05.457 a three-finger swipe on the device to the next Space.
- 01:55:06.191 "Selecting window 8021 Google Chrome —  frame (855.0, -436.0, 979.0, 158.0) onScreen true": the device had
  the toolbar's window as a tile and it was tapped, 0.73 s after the swipe. Its place was 1,834 points to the right of its
  own.
- "no Accessibility window matches", a picture of 980 × 158 for 0.2 s, then "the window left the Mac's window list, though
  it is still open", and the device fell to the Desktop.

**Why.** The catalog looks at the Mac at once when a Space changes and again 0.8 s later (`WindowCatalog.watchSpaces`).
At the first of the two the window server already names the Space that will show, while the screen still has the windows
of the one that goes, on their way out. `CatalogWindows.look` judged a full-screen Space that does not show only among the
windows off the screen: with all of them still on it, nothing took the toolbar's window for what it is, and the app's
window was listed as an ordinary one, without its mark. An ordinary window is moved or fitted when it is picked, which
is how a tap in that moment could take it out of full screen (#456's second half). The next look put both right, so the
white thumbnail was there for 0.8 s at every swipe away from such an app.

**What changed.** One rule, `CatalogWindows.sliding`: the windows of a full-screen Space that does not show are those no
screen shows, and, with none of them so, those the screen still has. `look` judges them together with `filling`, as it
does at rest, so the toolbar's window is no tile for that look and the app's window is still one in full screen, with
all the Space had as its part (where it is at that moment: a pick in that instant is as it is, and `FullScreenPick.Follow`
takes one sighting of another part for what slides past). Some of a Space's windows off the screen and some on it is no
slide: a window kept on every Space is open in each, so then only the ones off the screen count, as before. Nothing else
changed: `WindowCatalog` already takes `look`'s toolbars out of the list and its marks into it.

**Decisions.** No memory of which windows were toolbars: the log's case needs none, both windows of a Space slide as one
(the toolbar's 1,834 points are the only measure there is, and the rule asks only that the two are the same distance from
their places). No switch: it only makes the list during a slide what it is before and after.

**Verified (2026-12-25, with a device connected to this Mac all evening, so nothing was compiled to run here):**
- A port of the rule, the new cases and the check's stand-in Mac to Python
  (`~/Downloads/sill-handoff/next/open-bugs/scratch/port456.py`): 27 of 27 new cases and 1,500 sessions (60,000 looks, 2,559
  of them with a full-screen Space sliding away, 1,293 with a toolbar a tile would be made of), 230,260 checks, none failed;
  with main's rule 3,874 of them fail; each of the six new mutants fails some.
- The check and its module type-check (`swiftc -frontend -typecheck`, 24 s, one process).
- Every mutant pattern of `full-screen-windows` (120), `full-screen-exit` (65) and `catalog-windows` (46) is still found once.

**Not verified:** the Swift check itself, its mutants and `run-all` (CI runs the checks; the mutants wait for a quiet Mac:
`Tests/checks/full-screen-windows/run.sh --mutants`). No real app was put in full screen and no Space was swiped: that
would take over this Mac's screen. Whether macOS always moves a Space's windows as one during the slide is known from one
line of the log.
