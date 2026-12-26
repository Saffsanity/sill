**The Virtual Desktop check asks for a rate and a limit under 24 (2026-12-24, branch `vd-rate-floors` from main at c325b0c).**
A check alone: no app code changed.

What: `Tests/checks/virtual-desktop/main.swift` gained two rows. `VirtualDesktopSize.rate(screens:asked:limit:)` counts a device's
rate and the Mac's limit as 24 at least (`max(24, …)` twice), and no row asked it with less, so the two mutants that take a floor
out ("the rate's floor left out", "the limit's floor left out", in mutants.py since the rule of 2026-12-23) were never caught: 0 of
2 on main. Found by the mutants run of the 90 fps branch (67 of 69), which showed the same two.

Why a 100 Hz screen: of a 120 or a 60 Hz screen the floor changes nothing that can be seen (24 and 10 both divide 120; 60 comes out
as 48 against 60, which would do too), and a 100 Hz screen is the case the rule's own comment names (an iPad's external display).
24 gives 96 there, 10 or 0 taken as they are give 100.

Verified: `Tests/checks/virtual-desktop/run.sh`: 135081 checks, 0 failed. `mutants.py "the rate's floor" "the limit's floor"`: 2 of 2
caught, each by its own row (0 of 2 on main before). `Tests/checks/run-all.sh repo-rules`.

Not verified: the whole mutants run of this check (69 mutants, about half an hour) was not run again: the two rows are additions and
change no other row.
