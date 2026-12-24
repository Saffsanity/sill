**The Mac's menu bar icon matches the icon picked on the iPhone or iPad (2026-12-21, branch `menu-icon-follows` from main at 43765e5).**
Issue #495; Noah, 2026-12-15, in his list for this release: "The Mac's menu bar icon matching the icon you picked on
your device". Since 0.7 a person picks Sill's app icon on the device, one of eleven; the Mac's menu bar kept the original's.

- **The drawings.** StatusGlyph draws all eleven in code, as template images of the size it always had (21 × 18 points),
  in the status item's four states: the drawing's own screen or window is empty (idle), holds a dot (a device is
  connected) or is filled (streaming), and a badge sits at the lower right (Sill needs attention). The original's is what
  shipped, compared with main's at 1x, 2x and 3x: no pixel differs. Straight outlines sit on whole points, so a 1x
  display draws them sharp. The pocket player and the pointer are left out under the badge, which would leave slivers.
- **What the Mac learns.** `appIcon`, optional, in the hello (kind 23) and in each second's stats (kind 12): the raw value of
  AppIconChoice. In the stats too because Settings, where the icon is picked, is a session's: said in the hello alone, a
  change would reach the Mac only at the next connection. An older Mac skips the key; a device from before says none, and
  nothing changes. A name the Mac has no drawing of (a later icon) shows the original, is kept as it came, and Settings
  says why.
- **Whose icon.** Only a paired key's is taken (as a device's own name in #542). Sill for Mac keeps the last word of each
  paired device (`deviceIcons` in its defaults, the last one at the end), and the last one decides: the device that
  connected last, or changed its icon since. Removing a device brings the one before it back. DeviceIconWatch hands on
  one change every 0.9 s at most.
- **The switch.** Settings › General, under Launch at login: "Match the menu bar icon to your iPhone or iPad", on by
  default, with what shows now and whose it is; off, a picker of the eleven, which starts at the one on show.
- **Checks.** `menu-bar-icon` (new): the names and titles held to AppIconChoice's, so a later icon without a drawing fails;
  the rules, against 20,000 random steps; the words; and every drawing in every state at 1x and 2x by its pixels (no
  trace, no blob, not cut off, two states and two icons always apart, its own marks in place, no hole through what it is
  drawn over). `compatibility`: the field both ways. `Scripts/menu-icon-check/live.py` (loopback, two paired test clients
  and the bare app): 11 of 11.
- **Looked at.** The previews' glyphs-1x.png and glyphs-2x.png: each icon in each state at its own pixels on a light bar, a
  dark one, a blue one, a pale one and the menu's highlight, then enlarged.
- **Not here.** Sill for Mac's own app icon stays the original (docs/app-icons-plan.md). A device's Settings say nothing
  of the Mac's menu bar: it cannot tell whether that Mac follows.
- **For Noah to try:** pick another icon on the iPhone while it is connected and look at the Mac's menu bar within a second;
  then the switch, and the picker.
