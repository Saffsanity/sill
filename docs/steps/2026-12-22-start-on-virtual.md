**Start on the Virtual Desktop: a device's own switch, off by default, that connects it straight to the Virtual Desktop and puts that first on its Desktop button (2026-12-22, branch `start-on-virtual` from `test-build-071` at 2eb9748).**

Noah, 2026-12-22, of two mockups (a switch, or a choice of three): "Go with the switch, "Start on the Virtual Desktop",
and when that is enabled, Virtual Desktop should be the first display shown on the Desktop button".

What it does (docs/DEVELOPMENT.md, "Start on the Virtual Desktop"):
- The row: the device's Settings › Picture and Display, after "Applies to every device…", right above Bring Windows to
  the Desktop. Dimmed with one line while the Virtual Desktop is off, and for a Mac before it ("Needs a newer Sill…");
  no row for a Mac without the Virtual Desktop.
- On, a device that connects while nothing streams is shown the Virtual Desktop first. Off, its switch off on the Mac, a
  Mac that cannot make it: the main screen, as before.
- On, the Desktop button counts from the Virtual Desktop: the first dot, "1/7", VoiceOver's "Virtual Desktop, 1 of 3",
  then "Display 1, DELL U2723QE, 2 of 3" on "Desktop 1". A display keeps its number.

Why not on the device alone: no message lets a device pick a stop. The Desktop button only asks for the next one (kind
47, refused unless the Desktop streams already), so a device could reach the Virtual Desktop only by way of the main
screen (and every screen between). So the device's hello says `desktopStart` 1 and the Mac starts it there; the window
list's `desktopStart` 1 says the Mac can. The order needs nothing of the Mac: its cycle is one circle, in which the
Virtual Desktop, the last stop, comes just before the main screen, so the button only counts from another place, and two
devices with the switch set differently agree on every stop.

No main screen on the way (`startOnVirtualDesktop`), three cases:
- The list names the Virtual Desktop before it is made (`DesktopDisplays.listed`), so the button never says "Desktop 1"
  while macOS makes it (about a second).
- The device's size can come just after its ask: the Mac waits for it, a second at most, so the display is made once.
- Back just after the Virtual Desktop went (its wait over, the 3 s between two changes of the Mac's displays not): the
  Mac waits the rest of the 3 s with nothing streaming, where a step shows the main screen meanwhile (`startWait`).

Defaults taken, for Noah to confirm:
- A device back within the 30 s in which the Mac keeps the last screen someone stepped to returns to that screen. If
  nobody stepped, it starts on the Virtual Desktop.
- A device that joins while another streams sees what that one shows.
- Connecting to a locked Mac shows its lock screen; unlocking goes to the Virtual Desktop.
- The Mac's pointer goes to the Virtual Desktop's middle as it starts, as after a tap on Desktop.
- The tour's Desktop row says "the Virtual Desktop first" with the switch on; no row of its own (it names no other row
  of this page beside the Virtual Desktop).

Verified so far: the checks desktop-displays (267), compatibility (394), virtual-desktop (109,848), settings-menus (367),
tour (1,097,641), desktop-pick, vd-apps and repo-rules pass; the Mac's and the device's sources type-check. Queued when
this was written: the Mac's build, `Scripts/desktop-check/start.py` with live.py, bring.py and apps.py, the mutants, and
the photos (`Scripts/harness-photos/start-on-virtual-duo.cases`).
Not verified: a real Virtual Desktop on a real Mac (test hosts only say they make one).
