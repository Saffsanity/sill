**Eight small faults of the first photos off the Duo: the connect tiles, Settings, two words and the tour (2026-12-24, branch `sim-fix-screens` from main at c325b0c).**

Main was photographed for the first time on an iPhone, an iPad mini and an iPad Pro (iOS 27.3; docs/steps/2026-12-24-sim-273.md,
pull request #655). This branch takes the faults of the connect screen, Settings, the words and the tour, each in its own
commit so that one can be dropped. The numbers are that reading's.

- 6, the connect tiles: a Mac's name on up to two lines, then cut in its middle, so its end shows (it was one line cut at its
  end: "Noah Saffer's MacB...").
- 13, the connect tiles: every tile of a row as tall as its tallest (`ConnectionList.tileFrames`, laid out by ContentView's
  `TileGrid` in the LazyVGrid's place, which let each keep its own height). A name with no word under it stays in the middle
  of its band; one with a word starts at the top, level with its neighbour's.
- 7: an iPad is told iPadOS under Picture in Picture and in Stats for Nerds. Left: console lines, the DEBUG tests' own words
  (-SillLatency, the frame test) and the DEBUG dictation record's header.
- 14, Settings > Files and Photos: each symbol in a box as wide as Send Photos', the widest, at every text size (that symbol
  itself, hidden, is the box), so the words begin on one line. Stop Sending, in the same card, too.
- 9, Settings at very large text: the system's menu picker keeps room at both sides of its words, so a value under its title
  stood about 19 pt further in than the card. Under its title it is now the same system menu with the value written as the
  row's words (`MenuPicker`, `underItsTitle`); beside its title nothing changes. Quality's, and the three others of the kind
  (Picture Smoothing, Use Option as Command, Caps Lock).
- 15, the tour: a card over its targets has no shadow when it would fall on them (`TourPolicy.shades`: 24 pt down and 30 of
  blur against the lit part); every other card keeps it. Turning the shadow upward instead would have laid the footer's own
  shadow on the card's words.
- 11, an iPhone on its side: the bar's colour stopped 62 pt from each end. Nothing says it was meant: the line is from the
  first top bar (28aa012, 2026-09-22), built for the iPad, whose sides have no safe area, and its comment says "The bar's
  colour runs to the screen edge". It now reaches both ends, in the swipe in's preview too. Not on the Duo
  (`FoldInfo.barReachesEnds`): there it is meant, "The column beside the bar stays empty (branch duo-corner draws its style
  there)" (docs/steps/2026-12-20-duo-cover-rows.md, part 2).
- 8, left: Resolution's and Frame Rate's choices stay small at very large text. They are the system's segmented control, whose
  words do not follow the text size; larger ones would need a control of our own, or a menu in its place.

**The blurred connect screen on an iPad's side- photos is the harness's.** It is the system's scroll edge effect on a scroll
view that the harness drew a quarter turn round (`LayoutHarness.Fit.turned`), so that it lies along the simulator's own top and
bottom edges: the cause docs/steps/2026-11-18-settings-pane.md found by photos for Settings. A device's window turns with its
screen, the app's own code turns nothing, and the same screen drawn upright (up-, half- and over-connect) is clear. Inferred
from the code and those photos, not seen on an iPad on its side. Nothing changed for it.

Verified (2026-12-24, this Mac): the whole iOS app typechecks for the simulator, Debug and Release; connection-list (460 checks,
81 of 81 mutants), picture-in-picture (386, 51 of 51), stats-for-nerds (311, its two new mutants), tour (1,097,649, its six
new), duo (465,701, its two new), settings-menus, settings-look, settings-pane, full-rate, full-screen, thumbnail-hold,
dictation-record, device-idle, text-field-keyboard and hardware-keys pass.

Not verified: how any of it looks. The photos were queued, not taken, when this was written. Two line breaks and a cut in the
middle, a tile filling its row and the menu's value in line are SwiftUI's to do and only a photo shows them.
