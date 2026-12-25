**Stats for Nerds: a switch in This iPhone (This iPad) that shows the stream's figures over the picture, as a strip or a panel with Copy (2026-12-21, branch `stats-nerds` from main at 43765e5).**

Noah, 2026-12-20: "Also let's add a stats for nerds toggle that adds everything you'd expect, run it by me before
starting the implementation, with mockups"; shown the mockup (next/stats/MOCKUP.html in the handoff folder), he answered
on 2026-12-21: "Both sizes, add the copy button." docs/stats-plan.md has what it shows, where each figure comes from,
the defaults and the wiring each open draft needs.

What it does:
- Settings › This iPhone (This iPad): **Stats for Nerds**, off unless turned on, kept per device. On: a strip at the top
  left of the picture, `116 fps · 7 ms · 18.4 Mbps · Wi‑Fi`; a tap opens the panel (Picture with the minute's graph,
  Network, Mac, This iPhone, Sound while it plays) with Copy; a tap on its title folds it back. The size last used is
  kept.
- It moves to the next free corner off anything marked `.statsKeepOff()` (the recording's light, the link's line, the
  chips, Full Screen's hint, the locked Mac's card, the Keyboard toggle): `StatsForNerds.place`, pure and checked.
- The Mac's own figures come in kind 58 (MacStats.swift), asked for only while the switch is on, from a Mac whose window
  list says `stats` 1, to a device whose hello said it: macOS, the model, the encoder, the encode time, frames captured,
  encoded and skipped. An older Mac: one line, "A newer Sill for Mac shows more here."
- Copy leaves out the Mac's name; the figures hold no device name, address or identity.

Decisions taken here (Noah's to confirm, in the pull request):
- The switch off by default, last of This ‹device›'s own rows, before Keys (DEFAULT told to Noah).
- Top left, then top right, bottom left, bottom right (DEFAULT told to Noah); upright, the panel stays on the picture and
  scrolls rather than covering the trackpad and keys below it.
- The strip first; the size last used kept (DEFAULT).
- Left out rather than guessed: the time to decode a frame (the display layer decodes inside itself and tells no time),
  loss and resends (nothing public on iOS gives them for one connection).
- The Mac's battery only through the window list's `macBattery` of branch duo-real (no second reading of it on the
  wire): none on main; the wiring is one line in StatsSampler.figures when the two meet.
- The debug `-SillHUD 1` readout is kept as it was.

Results (2026-12-21, draft #574):
- Built: `swift build -c release`; the iOS app for the simulator, Debug and Release, no errors.
- `Tests/checks/stats-for-nerds` (new) 136 checks, 37 of 37 mutants (the first run's four survivors: two were the same
  rule written twice, now once; two untested, now tested). `compatibility` 320 checks with kind 58's, its 14 new mutants
  caught; `protocol` passes, its kind 58 mutant caught. `display-wake` and `pointer-control` count every kind there is:
  58 decided in both (not a person at the device; known).
- `Scripts/stats-check/run.sh`, the loopback gate: 16 of 16. The device that asked got 9 figures in 9 s, a second apart
  (about 150 bytes: software encoder, macOS 27.2.1, the model, encode 14.5 ms, worst 42.1, 58 encoded, 3 skipped, no
  capture counted on a synthetic host); one that stopped at 4 s none after; one that never said it and one with no hello
  none, and both still streamed.
- Merges (git merge-tree, nothing touched): onto duo-c, duo-real and gamepad, each only lines both sides added at the
  same place (sillclient.py's lists, the kinds' held list, the hello's line, the Settings row beside the game controller's,
  the docs); every insertion that could move was moved off the others' lines first.
- Not done: harness photos and the overlay's CPU on the simulator. harness-photos refused: the agents' Duo needs 3 GB for
  its first boot over the 10 GB floor, and about 11 GB were free. The cases are in
  `Scripts/harness-photos/stats-duo.cases` (with `--cpu=S`, new in photos.py, for the CPU against the switch off).
- Not measurable, left out: the time to decode a frame; loss and resends.
