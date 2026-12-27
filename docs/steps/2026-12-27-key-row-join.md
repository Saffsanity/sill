**The keys Sill for Mac does itself, in the key row of one's own, and combinations by their character (2026-12-27, branch `key-row-join` from #762 at a1cc6150f with #763 at d43641c40 merged in).**

Noah, 2026-12-27: "I would ship all the presets, all the new keys, everything that you think is feasible." #762 has the row, #763 the Mac's side
of 14 keys; this joins them, adds three, and mends a fault #762 found: a combination pressed the key in the US place.

- **Seventeen keys come and go with the Mac's list** (`KeyRowMac`, `MacKeyLink.offered`): `Need.mac`'s names are `MacKey`'s now. A preset keeps
  their places where #762 left them out: it was picked for good, and a Mac that is locked says none, so a preset picked then would have
  lost them. The editor says which are not drawn; with the Mac's switch off it says that of Shortcut, for the device can tell it from an older Mac.
- **What the Mac answers** shows where Sound's line does (`StreamClient.keyNotice`, `NoticeLine`), the key itself a check mark for a moment, a
  toggle its light. The Mac's words as they come; the device's own only where the Mac's `say` is a name (a speaker, a color).
- **Sleep is held** for a second, as the mockup's words had it: `ModifierHold`, whose order of a quick tap in a sliding row is known.
- **Switch App's tap** is the Mac's where the Mac has it, because it takes along a device that watches one window; held, it stays ⌘tab.
- **Open** also takes an app, by kind 7 as the Apps list does; the key still waits for a Mac with the keys, so that it is one key.
- **Quick Note, Notification Center, Control Center** are macOS's own shortcuts 190, 163 or 212, and 211 in the window server's table (fn Q, fn N, fn C;
  read on 27.3), pressed as Stage Manager's is and as the trackpad gestures' have been since September: Accessibility, which Sill has,
  and no new permission. The table is read by the two getters SymbolicHotKeys has always used, which Apple does not document; where they are missing the keys
  macOS comes with are pressed. **Dark Mode** stays out: Automation is a new permission.
- **Combinations by their character** (`InputEvent.combination`, the list's `combinations`): the device sends "z" with ⌘ and the Mac looks where Z is on
  its layout **while ⌘ is down** (UCKeyTranslate with cmdKey): Russian and Greek have Latin letters only then, and Dvorak – QWERTY ⌘ moves them.
  Tried on Apple's own layouts, read and never selected; nine are kept in `Tests/checks/combination-keys/layouts.json`.
  Shift and Option are added where the layout needs them, not to a digit (⌘4 on a French keyboard is no ⇧⌘4), and never into ⇧⌘3 to ⇧⌘6 (Turkish: + is ⇧4).
- **One place decides for an older Mac**: every sender makes the new event, and `StreamClient.sendInput`, the last word before the wire, turns it into
  the old keys (`KeyChord.usPress`) for a Mac that does not say `combinations`. The check holds them to the old events one by one.
- **macOS's own two**: the next window (⌘`, 27) and Look Up (⌃⌘D, 70) are matched by the key's place, not by a menu, and may be changed, so the Mac presses what is set.
- **A latched ⌘** with a letter from the device's keyboard had the same fault, in the same function, and so had the clipboard's Paste Right Away on
  Dvorak (⌘K): mended here with it. Not mended: Sill for iPad run on a Mac, whose key commands name the US key (`ForwardedKeys.shortcutCommandKeys`).

- **More Keys is no lazy grid any more** (`KeyGrid`): on an iPhone, scrolled to the end, a photo showed a group with its room and none of its keys. Why was not proven;
  laid out at once, the same photo five times has them.
- **`lid-lock` reads `shutdownForExit` 1,100 characters far**: #763's line there pushed `endLidAwake` past the 900 it read.

**Learned**: `[character: key]` alone is not a layout: "+" on Dvorak – QWERTY ⌘ is where "=" is while ⌘ is down, not where Dvorak types it.

What was run, what was not, and Noah's steps are in the pull request's description.
