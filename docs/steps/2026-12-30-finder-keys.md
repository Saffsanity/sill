**AirDrop and Hidden Files on the key row go to Finder, not to the app in front (2026-12-30, branch `finder-keys` from main at 6861903).**
Found by reading (bug-coordinator-1, 3). The two keys (docs/steps/2026-12-27-key-row-customize.md) open Finder with kind 7 and send ⇧⌘R or
⇧⌘. 0.8 s later. An app a device opens takes no focus on the Mac, on purpose; it comes forward only when its first new window is picked.
With a Finder window open already there is no new one, and otherwise the window list is looked at every 2 s. So the shortcut went to the
app in front: ⇧⌘R in a browser loads the page again.

**The mend, on the Mac alone** (0.8.0 for iPhone and iPad is with Apple). `FinderKeys` (pure, `Tests/checks/finder-keys`): one of those two
shortcuts, from the device that opened Finder at most 3 s ago, once. The Mac brings Finder forward, waits until it is (2 s at most, asked
away from the main thread) and presses the shortcut there. Finder not in front by then: it is not pressed at all, and counted
(`win.finderLate`, with one line).

**Decisions.** Not pressed rather than pressed elsewhere, for it means something else there. Opening Finder from the Apps list stays as it
was: only the shortcut brings it forward.

**Not mended:** the picture. Finder opened this way still counts as an app opened from the device, so on the Desktop the picture can go to
Finder's window alone. The Mac cannot tell a key from the Apps list, nor whether that device has Bring Windows to the Desktop on.

**Not verified:** nothing was pressed on a Mac. Shortest try: Safari in front with one Finder window behind it, AirDrop on the key row.
