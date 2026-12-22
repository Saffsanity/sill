**Guards and log lines for the reports whose cause was unknown: #380, #357, #333, #332, #472, #502 (2026-12-21, branch `bugs-guards` from `test-build-071` at 2eb9748, with #583 (`fix-576`), #580 (`fix-host-stall`) and #586 (`fixes-071-ios`) merged in).**

An agent that only read and thought (`bugs-unknown`) went through the reports nobody had explained and left a report and two
patches it had never compiled. This branch judged each part against the code and the reports of others, and built what held.

## What was found on the way

- **#357's rule is known now, and it is macOS's.** A virtual display gets a number (`CGDisplayUnitNumber`) by how many
  virtual ones are there as it comes, never by which numbers are free; two with one number are one to ScreenCaptureKit. The
  night of 2026-11-12 fits to the last digit (Sill Desktop 3, the dock's monitors 4 and 5, every later pick 5), and public reports
  of three other programs that make displays, October to December 2026, measured the same, one in a test of its own and one with a
  Sidecar iPad. The report counted every display "plus two"; it is the Mac's own display ports plus the virtual ones, so a monitor
  on the Mac's own port should never share one, and nothing is done without cause there. The first frame's rectangle is the
  wrong display's when it happens (another program's log), so the new log line does say it.
- One of those reports adds that sharing a number even for a second mixes up the other display's list of modes, and dropped the way
  taken here (one more display beside the first) for that reason: there the other display was its own, and could be made again too.
  Sill cannot make a person's monitor again. On Noah's Mac twenty makes with a monitor's number (2026-11-12) left the monitors as
  they were. If a monitor does change, DisplayFacts' lines say so. It may also be what #333 is, on a dock.
- **0.7.0's guard could not hold in #380's pattern**: a display that came up put the count back at once, and four of the five
  stops came as Sill made that display again for its menu bar.
- The second make at every run's first pick was ours: 24 points guessed for a menu bar that macOS 26 and 27 draw 30 or 31 high.

## What changed, and why so

- **`DisplayMakeGuard`** (#380): the count goes back to 0 only once Sill has lived five seconds with a display, and the marker on
  disk belongs to the newest make alone, by its number: the end of the display being replaced never takes it. The report's flag
  "a make is under way" would have let one role's display clear the other's.
- **`DisplayNumbers`** (#357), through `SillDisplays.waitUntilUp`, which every display of Sill's now goes through (the stage's, the
  Virtual Desktop's, a Mac with no screen's): one more is made beside a display that shares a number, three in all, and those
  before go only once the last is up. The patch removed the first before the second was online and tried once; both of Sill's displays
  there as a dock comes back need the third. A streamed window's display, and the Virtual Desktop (`VirtualDesktopLife.Seen.shares`),
  whose number a monitor takes later, are made again once the displays have been quiet for two seconds. With no number to be had the
  window streams where it is, and nothing is tried again until the displays change.
- **`VirtualDisplaySize.menuRoom`**: 40 points for the bar from macOS 26 on, 24 on 14 and 15 as before, and the same room at every
  make. The patch's 40 everywhere gave macOS 14 and 15, which never had the second make, two sizes in one run, and macOS keeps an
  arrangement for one size.
- **`StageWait`** (#333): the stage's display waits, empty, for the next pick once the Desktop is picked. Ten seconds, not the patch's
  thirty: 14 of the 16 makes within thirty in Noah's log came within ten. Never with the Virtual Desktop there or asked for: made
  beside the waiting display it would have taken a number too high, and the next pick would have been #357 with no dock at all. Nor
  on a locked Mac, with no screen, with nobody there, with another display's number, or once macOS made it the main display, as in
  #576: the menu bar would wait on it with it.
- **`DisplayFacts`** (#333, #380): a line for each of the Mac's screens that a make or a removal changed, 1.5 s and 6 s after, none
  otherwise. **"Displays: making Sill's display for a window, …"** is in the file before the private calls.
- **`MainWatch.closely`** (#380): for ten seconds after each make or removal of a display the main queue is asked every second, and a
  hang is said, with the main thread's calls, after five. The watch of #580 says one after 60 s; that person opened Sill again 20
  to 31 s after four of the five picks, and a forced quit leaves no report.
- **`LastRun`** (#380): a run that ended without quitting is said at the next launch: macOS's own crash report of that very process
  in one line (what, where, the fourteen innermost calls, what Swift said), or that there is none, and the log's last line before.
  The mark names the Mac's start by macOS's own name for it, not by a clock.
- **The Locked line** says so when it only means that macOS did not answer within half a second.
- **`WindowsByID`**: a window listed twice ends neither Sill for Mac nor the app on the device. Nobody has seen one.
- **Full Screen** (#472): with the controls hidden, a window smaller for under two and a half seconds brings nothing back. Settings'
  row, gray whenever a hide could not start, says why under it: until now it did for the window's size alone, and was gray with
  no word of it while the Mac was locked, the link behind or nothing streamed. The patch had a card for these, which the gray row
  never lets a person reach; the card stays for what comes in between, a tap taken and then nothing hidden, never for Start in
  Full Screen, which waits its turn. Both are in the Mac's log (`ClientStats.note`, `DeviceNote`), from a paired device alone.
- **The pairing window** (#502, #515): a notice behind it while screen sharing leaves it out, which whoever looks from afar sees in
  its place, and a line each time it shows: on which screen, and who can see it. Said so that it holds for a code, an outcome and
  a pairing that has run out.
- **The support page** (#332): macOS hides protected video on every screen while any app captures one.

**Left out:** the report's part H, how the iPhone app last closed by itself (#526): not in this branch's brief, and what a device tells
a Mac of its crashes is Noah's to decide.

