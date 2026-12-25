**The bar and the key row in iPad windows: six faults of the first photos off the Duo (2026-12-24, branch `sim-fix-keyrow` from main at c325b0c).**

Main was photographed on an iPhone, an iPad mini and an iPad Pro simulator (iOS 27.3) for the first time. Six of the faults
read from those pictures are the stream's bar and its key row. Their numbers are that list's.

- **2, Menus gone from the bar of the narrowest iPad window (375 pt).** The bar left it out where a whole thumbnail would not fit
  beside it. `DuoPosture.barRoom` turns that round: no button ever goes. In a row too narrow for the usual sizes the gaps close
  from 12 to 8 pt, the buttons get narrower to keep one thumbnail whole, to 52 pt at the least ("Settings" is 44.5 pt), then the
  strip shows a part of a thumbnail, and where it would be under 44 pt there is none and the buttons share the row (320 pt; windows
  come from Apps and the Mac's Window menu). At 375 pt: five buttons of 52 pt and 47 pt of thumbnails. The landscape bar follows the
  same rule, so a small wide window (460 x 400) has Menus too. `MacMenuButton.fits` is gone. Not changed: Spotlight's place in a
  bar on its side, which still wants a whole thumbnail beside it.
- **3, Keyboard changing places.** It is the row's last cap everywhere, Spotlight before it (`Group.tools`). The main session's
  decision, for Noah to see: it changes the Duo's row over the Desktop, without Mic and Camera.
- **5, no Keyboard key on F1 to F12's page.** True of every halves' row without Mic or Camera, and of the split row (under 600 pt)
  always. The page now ends with Keyboard, where and as wide as the row's own page has it (`PhoneKeyRow.FunctionLine`); the F keys
  share the rest, 5 to 8 pt apart, and Keyboard gives way only where they would get under 44 pt (375 pt: 53 pt instead of 63).
  A cap in both pages, not one that stands still beside them, so the dots stay under the whole row's middle and `SlidingKeys` is
  untouched (#650 changes it).
- **4, "Camera" from edge to edge of its cap.** 38.3 pt of word in 39.4 pt of cap. The word has 3 pt of air at each side (`wordAir`)
  and shrinks to keep it, as it already could (to 0.8).
- **10, the words under the bar's buttons not level.** Every bar's symbols sit in a box as tall as the gear, the tallest
  (`BarMetrics.iconBox`), as the phone's rows already did with theirs. Settings keeps its place; the others come down to it.
- **12, the app badge cut flat.** Its ring reaches 8 pt under the thumbnail and the strip had 6 (the phone's and the compact
  halves'). The scroll view now reaches 2 pt past the strip at the top and the bottom, into the empty room between two rows; the bar
  is as tall as before (`WindowStrip.hang`).

The Duo. Its bars keep their sizes and its thumbnails. What changes: Spotlight and Keyboard trade places over the Desktop without Mic
and Camera; F1 to F12's page there has Keyboard and its F keys are 44 pt instead of 46; "Camera" on the inner display is about a tenth
smaller; the words under the bar's buttons come down by up to 3 pt to one line, on the inner display and on the cover sideways; on
the cover upright the badges are whole.

Verified: `Tests/checks/phone-key-row` (K13: Keyboard's place on every page at the photo cases' widths and at every half point from
292 to 1,400 pt) and `duo` (`barRoom`), with their mutants; both builds of the app typecheck. Not verified: the photos are queued;
nobody has touched any of it on a device.
