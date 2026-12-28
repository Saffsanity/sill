**Use When Open Flat: the iPhone Duo's laptop layout with the Duo open flat and upright, behind a switch (2026-12-27, branch `laptop-flat` from `laptop-keyboard`, #597, at 73e1d627d).**
Noah, 2026-12-27: "if I like the laptop mode enough with the addition of the controls in the touch bar type thing, then I might make that a mode for
flat usage as well", and in the evening: "Where's the option to use the laptop layout in general, even when the phone isn't half folded? Didn't we
discuss that?" Three points were proposed (the switch; the same layout open flat and upright; everything else as it is) and he said: "Build it."

**The switch.** Settings › Keyboard and Dictation › Keys, right under Laptop Keyboard, in its card, there only while Laptop Keyboard is on: **Use When Open
Flat**, `Sill.laptopKeyboardFlat`, this device's own, never sent, off unless turned on. With Laptop Keyboard off it does nothing, whatever is stored. It
stacks on #597 because main has the laptop pose but not Laptop Keyboard, the row it stands under.

**One layout, not two.** The stream screen reads the hinge and the fold once (`DuoPosture.read`). `asLaptop` (LaptopFlat.swift) turns "open flat, upright" into
"half folded" right there, before Full Screen's rule and before any layout, so whatever the laptop pose has, or gets from a later draft, is there open flat too.
iOS gives the fold's frame open flat as well, only marked inactive, and it is the same frame. Followed one by one:

| What | Half folded | Open flat, the switch on |
|---|---|---|
| The picture and the space the Mac is told (a Virtual Desktop's size) | above the fold, 653 × 439 | the same |
| Full Screen, Start in Full Screen, the swipe in | as open flat; the controls come in as the laptop pose's | the same |
| The bar, Aa, the key row, the Keyboard cap | under Laptop Keyboard, back while it is put away | the same |
| Put away, then bent or opened | – | stays put away: nothing changes on screen |
| The touch controller, a hardware keyboard, the tour | Laptop Keyboard steps aside, the halves stay | the same |
| Keyboard for Text Fields, Keyboard When Apps Opens | bring nothing up | the same, and their lines in Settings say so |
| The status bar, the link's line, Stats for Nerds | hidden; off the fold | the same |
| Turned sideways and back while a window streams | the book pose, then this | flat as without the switch, then this |
| Around iOS's camera pill | the bar sideways only | the same |

**Two things go by the display itself** (`bentInfo`, `\.duoBentFold`), because half folded is not what it is:
- iOS's own keyboard (the hold on the Keyboard key). Half folded iOS reports every keyboard as the whole lower page and Sill has to read where it really is; open
  flat it reports the keyboard as it is. Taken for the laptop pose, its place would never have been known and the key row over it would have gone.
- Settings. Around a fold it comes apart into two lists; the finger that turns this switch on would have had the page split under it. Open flat it stays the
  one list it is. Bending with Settings open still splits it, as today, until #677 (one list half folded too) is in.

The connect screen, before anything streams, is as it was. Battery: nothing new runs or redraws; it is one comparison where the posture is read.

**What the photos found (2026-12-27, 22:30).** Every pair flat and half folded came out the same picture, to the pixel, and everything without the switch as #597's. The
console beside them did not agree with one picture: turned sideways, the Mac was told 653 × 420 for a picture of 935 × 567. A turn swaps the upright layout for the
sideways one, and the upright one, while it goes, still gets the screen's fold: with this switch it had one and lost it, laid itself out once more and reported its size
last. A window or a Virtual Desktop would have been fitted to the wrong shape until the next change. Half folded and turned (#597), and flat without the switch, it did
not happen: nothing there changes the layout that leaves in time. Mended at its cause: each layout's size is kept under its own name and only the one on screen counts
(`PanelSizes`, LaptopFlat.swift; `panels` in StreamScreen). So a layout that leaves can say what it likes, whichever draft changes it next.

Learned: a photo of a turn proves the picture, not what the Mac is told. A case that turns or folds wants `--log`, and its `viewport:` lines read.
The first run's two Full Screen photos were one black each (the mock draws no picture unless asked), so they proved nothing and the run ended with exit 1; they have
`-SillPictureFill desktop` now.

**The words** are all in English for now, as the app is: there are no language tables in main yet (#740 brings them). New: "Use When Open Flat"; "Open your
iPhone flat, hold it upright, and you get the same layout as when it’s folded like a laptop."; and in place of Laptop Keyboard's own two lines while this is on, "When
your iPhone is open and upright, Laptop Keyboard takes its place." and "With Laptop Keyboard on and your iPhone open and upright, it always waits for that tap."
Whichever of this and #740 is second adds the four to `device-words`' `said.txt` (the iPhone Duo's switches only).

**The tour must show this switch before 0.8 is submitted** (Noah's standing rule: the tour covers every new setting). Not changed here.

Checks: `laptop-flat` (new), `text-field-keyboard` brought up to date. Photos: `Scripts/harness-photos/laptop-flat-duo.cases`.
