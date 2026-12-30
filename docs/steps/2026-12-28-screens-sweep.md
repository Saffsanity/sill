**One command photographs the app on every device and says what changed and what looks wrong (2026-12-28, branch `screens-sweep` from main at d46c44f).**
Noah, 2026-12-28: tooling "that allows us to automatically take screenshots of the app with all of the different devices in the
simulator automatically, so that we can check everything for visual consistency and any issues, and maybe we could have a couple
of permutations of settings in the app as well. Something that would be fast and efficient and allow us to develop and not
have to worry about each individual device."

`Scripts/harness-photos.sh --sweep` (docs/BUILD-AND-RUN.md, "The sweep"). It extends harness-photos: the same simulators, lock,
harness and rules. What cost the work before: every piece of work wrote its own cases file, waited four to seven seconds a photo
whatever the screen needed, and looked at each picture by eye, with nothing to say which of them had changed.

**Decisions.**
- One list in the repository: `sweep.matrix` (screens, settings sets, a text size, languages, and which of them each sweep takes)
  and `sweep.devices` (seven devices and their poses, on today's four simulators). A screen whose arguments a commit lacks is left out and
  named, so the lines for Laptop Keyboard, the key row's editor and the languages are in before their branches are.
- The app says when its screen is at rest and what is on it (`ScreenReport`, DEBUG, `-SillScreenReport`). So a photo waits only as
  long as its screen needs, and the layout can be judged with no picture to compare. A commit from before it is photographed
  after a fixed wait, and judged by the picture's words alone.
- Not both appearances everywhere: Sill's screens are dark whatever the device says (`preferredColorScheme(.dark)`), so a light
  photo would be the same picture twice. The first-time setup, the widgets and the Live Activity have a light look, and are taken in both.
- The baseline is on this Mac, not in git (`~/Library/Application Support/Sill agents/sweep-baseline`): pictures of every device would
  grow the repository with each change. It keeps what the rules found too, so only what is new is shown as new.
- A device without a simulator is drawn at its own size on the nearest one, as harness photos always did. It is taken on its own from
  the day that is made (`create-sweep`), which is Noah's to allow. What a drawn one cannot show: iOS's own status bar and
  safe area there, and its own keyboard's height.
- It never runs while a device streams from this Mac or it is on battery, and goes on where it stopped.

**What the first real sweeps taught** (2026-12-28, this Mac at a load of 150 to 400 with other agents' work).
- A photo costs 6 to 13 seconds there, a simulator's boot 2 to 26. `quick` is 70 photos on three simulators: 10 to 15 minutes and 30 MB.
  `full` is 553: over an hour, about 250 MB; not run whole, but nearly every screen of it on one pose (80 photos, 36 MB).
- The app's layout at rest is not the picture at rest: a photo is taken again until two in a row are the same.
- The rules need to know which list a control is in: 330 findings, nearly all false, became 51 and then 25 once each element said its
  scroll view, that one's own, and what shows of it there, and once what lies beside a modal screen was left out as VoiceOver leaves it.
- iOS's scroll edge effect goes by the window and not by the harness's turned drawing, and blurred most of a list on a screen on its
  side (known since 2026-11-18). The harness now leaves it out where it turns a screen.
- A simulator draws the Dynamic Island in one photo and not in the next: it is left out of the comparison.
- The same commit twice: 0 of 70 changed. A commit with ten points more under "More Settings": the ten Settings photos that show
  the heading, the two that show it beside a page, and one more, falsely: iOS had drawn the island in it. That has its rule since,
  tried on made-up pictures; the photo itself was not taken again (the Mac went on battery).
- Reading a photo's words failed once, inside macOS (the Neural Engine). It is tried on the processor then, and a photo without its words
  is compared all the same. That too has not met a real failure since.

**Not a fault of the sweep, found by it** (for whoever works there next): Done and the way back in Settings are 42.3 points high; Stats for
Nerds' Copy is 27 and the pairing overlay's Cancel and Enter Code Instead are measured at 18 (their touch area may be larger); the key
row's Keyboard on the Duo half folded is 41 wide. In Settings in one column, the first list stays among VoiceOver's elements under the page that is open.
