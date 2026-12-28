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

