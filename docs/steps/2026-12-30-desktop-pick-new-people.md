**Bring Windows to the Desktop is on for new people only (2026-12-30, branch `desktop-pick-new-people` from main at 6861903).**

A tester of 0.8.0 wrote that since the update the windows they pick are "just being brought to the front on the main display". Noah: "I thought
we wanted it to be on by default for new users but not for existing users?", and for everything from now on: "unless I explicitly say
something should be on by default for existing users, don't make it a default."

- **What a device starts with.** The switch's own default stays on, which is a new person's start. Someone who used Sill before the first-time
  setup came has it stored off, once, at the first start of a build with this. The decision is the setup's own (`SetupPolicy.launch`, in
  `SetupMemory.init`, before anything of Sill's is stored): `usedBefore` is that launch passing somebody with no `Sill.setup` kept. No second test.
- **The Mac's old Open Apps on the Virtual Desktop** can only turn the switch off now (`DesktopPick.seed` takes the switch as it is). For someone
  who used Sill before it is not asked at all: their start counts as the first value (`seededKey`).
- Fill the Desktop is untouched: it does nothing while the switch above it is off, and is on once that is turned on.

| Stored as this build first starts | Bring Windows to the Desktop |
|---|---|
| nothing of Sill's (a new person, a deleted app installed again, a new device without a backup) | on; off if their Mac's old Open Apps on the Virtual Desktop was turned off |
| something of Sill's or a saved Mac, no `Sill.setup` (0.7 and before) | off, stored, whatever the Mac's old setting was |
| the same, with a value of the switch already (a test build between the switch and the setup) | that value |
| `Sill.setup` 1, 0 or -1 (0.8.0's setup passed, owed or put off) | what it was: the value stored, else on |

A device restored from a backup is what the backup holds: one of 0.7 starts off, one of 0.8.0 keeps what it had. The iPad app on a Mac never
keeps `Sill.setup` and is not told apart (Sill is not offered there).

- **Nothing on the wire changes**: the switch is the device's own and is never sent, so docs/COMPATIBILITY.md stays as it is.
- **Not as in 0.7**, for someone who updates and uses the Virtual Desktop: there an app picked from Apps opened on it by default (the Mac's Open
  Apps on the Virtual Desktop); with this switch off it shows by itself (Noah, 2026-12-15: "if the toggle is off ... it then triggers a virtual window").
- **Words**: What's New (docs/app-store-metadata.md) and the support page say who has it on. No sentence in the apps changed: the footnote
  under the switch says what each way does and was right for both, and neither the tour nor What's New in the app names the switch.
- **Checked**: `Tests/checks/setup` plays every row of the table through the launch, the start and a Mac's settings; `desktop-pick` has the two
  rules' truth tables; rules.py holds the order in `SetupMemory.init` and the two keys it writes. `setup` 1,080 cases, 248 of 249
  mutants (the one missed, "nothing chosen is always Direct Touch", was so before and changes nothing: nothing chosen already is Direct Touch);
  `desktop-pick` 194, 118 of 118; the app builds in Debug for the simulator.
- **Not verified**: an update from the App Store's 0.7.0 on a real device.
