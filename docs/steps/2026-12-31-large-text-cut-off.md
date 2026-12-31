**The locked Mac's card and the recording note fit at the largest text sizes (2026-12-31, branch `large-text-cut-off` from main at 68619031).**
Both take no touch, so what did not fit the picture or screen could not be scrolled to. The card (LockedMacShade) takes the largest text size at which all of it fits, at most accessibility1, and its title wraps.
A fixed cap was not enough: on the 375x667 layout German and a long Mac name were still cut off. The recording note is capped at xxLarge, as the clipboard's and files' chips are.
Checked in the simulator with mock data: the card at the largest size on 402x874 and 375x667, upright and sideways, English and German; default size pixel-identical to main. The note: largest size on 402x874, 375x667, Duo closed.
Not checked: a real device, a real Duo, iPad, other languages than these.
