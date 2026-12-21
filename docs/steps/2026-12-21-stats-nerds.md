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

Results: see the pull request's description and PROGRESS.md in the handoff folder (filled in as each hold ends).
