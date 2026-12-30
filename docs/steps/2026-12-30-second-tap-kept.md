**A second tap on another window, while the first is still opening, is kept (2026-12-30, branch `second-tap-kept` from main at 6861903).**
Found by reading. While the Mac changed from one source to another, `handlePick` dropped every pick without a line, so a tap on B
while A opened did nothing and A stayed. A change can take a second or more: the old capture stops, a window goes home from Sill's
own display, another is put there. It was chosen in September (docs/ipad-host-settings-plan.md, "The narrow queued pick") for one
reason: a device asks for the Desktop by itself once the window it watched closed, and that must not beat a person's pick. The
reason is the Desktop's alone.

Now (`PickMeanwhile`) a window picked in a change waits for its end, and the newest wins; a tap on the one that is opening after all
clears what waited. The Desktop is still dropped there, since the Mac cannot tell the device's own ask from a tap. Where it can, it
waits too: a window or an app brought to the Desktop (kind 54) while another window opens asked for the Desktop, which was dropped,
so the window came to a Desktop nobody saw. It is brought now once the Desktop is there.

A pick that waits counts as a pick (`picks`), so a minimized window tapped before it, still on its way out of the Dock, gives way.

The first window may show for a moment before the second: the change under way is not broken off. A device's own ask for a WINDOW as
it connects (`resumeSource`, what it watched) waits too: with two devices, one that connects in the very moment the other's pick
opens gets its window, and both show that, where the ask was dropped before.

Verified: `pick-meanwhile` (20,000 random runs of taps: what was tapped last streams; the rule as it was left another 7,638 times),
`full-screen-windows` (one line of it moved with the code), `full-screen-exit`, `desktop-pick`, `full-screen-where`, `source-change`,
`capture-restart`, `lost-input`, `log-lines`, `desktop-return`, `lock-policy`, `repo-rules`; StreamCoordinator.swift type-checks in the
whole module. Not verified: on a Mac. A synthetic host streams no windows.

For Noah: Virtual Display on, Bring Windows to the Desktop off: tap one window's thumbnail and at once another's. The second shows.
