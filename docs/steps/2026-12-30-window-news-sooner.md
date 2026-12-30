**A window you open, close or resize from your device shows there in under half a second, not up to two (2026-12-30, branch `window-news-sooner` from main at 6861903).**
Found by reading. The catalog looks at the Mac's windows every 2 s, and what happened to one is known at the next look: the window of
an app opened the plain way (`launchAsBefore`), a streamed window closed with Command-W, another tab, one resized by its app. A look
50 ms long after an average of 1 s; 2.1 s at worst, more behind a pass of thumbnails. Close, Minimize and Full Screen from the bar, and
an app opened with Bring Windows to the Desktop, look sooner already and gain nothing.

Now (`WindowNews`), for 6 s after a device's click or key and 20 s after an app opened, the window server's own list is read four
times a second: window numbers and frames alone, off the main thread. Once it differs from the last look's and has stood still for a
quarter of a second, the look runs. Nobody touching anything: the 2 s, as before.

Decisions:
- **After a device's doing only**, not all the time: battery (Noah's rule). What changes at the Mac by itself still waits for the clock.
- **It must stand still first.** A look at a window being resized starts its picture anew; four a second would do that all through a
  drag. For the same reason never while a device holds a button.
- **A streamed window gone at the last look is left to the clock.** On its way in or out of full screen it is off the list for a
  second or two, and the coordinator waits three looks for it (`missingPolls`), which count looks and not time. At most one look
  comes early there, so the wait is 6 s where it was 6 to 8.
- Not while the catalog looks out for a window leaving full screen (`FullScreenExit.looksSoon`), which has a pace of its own.

What it costs, measured in a scratch program on this Mac with 21 windows on screen: a reading 0.31 ms at the median, 0.83 ms at p95. At
rest one beside each look, 0.02 % of a core; while a person clicks and types, four a second, 0.12 %. And half a look more for each
change.

Verified: `window-news` (31 rules; 20,000 random changes over the loop in made-up time: noticed after 0.40 s on the average and 0.60 at
most, by the clock alone 1.07 and 2.10; 19 mutants), `catalog-look`, `full-screen-exit`, `full-screen-windows`, `lost-input`,
`repo-rules`; the changed files type-check in the whole module. Not verified: on a Mac with a device; a test host looks at no windows.

For Noah: 1. Stream a browser window, press Command-T on the device's keyboard, then Command-W. 2. Bring Windows to the Desktop off,
open an app from the device: its window streams soon after it shows on the Mac. 3. Drag a streamed window's corner from the device and
stop for a second without lifting: the picture does not blink before you lift. 4. In and out of full screen: the window goes on.
