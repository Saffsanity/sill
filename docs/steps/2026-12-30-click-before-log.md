**A click from a device goes to the Mac before Sill writes its line about it (2026-12-30, branch `click-before-log` from main at 6861903).**
Found by reading. `deliver` called `logClick` and then posted the event. The line ("Click at … → the streamed window") names the window
under the click, for which it reads every window on the screens: at most once a second, so nearly every single click waited for it.
Measured in a scratch program with 21 windows on this Mac: 0.31 ms at the median, 0.83 at p95. Now the click goes first, in the four
places: as it comes and held, a finger's and a Pencil's. Nobody feels 0.3 ms by itself; it comes off every click.

The line is written microseconds after the click is posted, before its app has answered it, so it names the window the click fell on.
Only a click macOS itself answers at once could in theory be named after the window it brought. Same work, so the same battery.

Verified: `log-lines` (a new rule of its scan, three new mutants, run here), `lost-input`, `repo-rules`; the changed file type-checks in the
whole module. Not verified: on a Mac.
