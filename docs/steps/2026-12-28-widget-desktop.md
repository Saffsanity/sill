**A widget's Desktop leaves the Virtual Desktop (2026-12-28, branch `widget-desktop` from main at d46c44f).**
Noah asked for the defects named before the widgets were merged (#710) to be mended. This was one: Desktop, tapped while the Mac's
Virtual Desktop shows, changed nothing. The wide widget Places First has Desktop and Virtual side by side, so a person meets it.

- **The cause.** `QuickOpenPolicy.decide` took "the Desktop streams" as done. The Virtual Desktop is one of the Desktop's stops, so it
  streams as the Desktop too, and nothing was asked. From a window whose Desktop was the Virtual one, that is where it landed.
- **Now** (`offVirtual`): from the Virtual Desktop, one step of the Desktop button (an empty kind 47), which goes to the main display,
  since the Virtual Desktop is the last stop. So nothing is new on the wire and every Mac that has a Virtual Desktop takes it. It
  goes by the same steps as Virtual with an older Mac (`bySteps`): looked at with the Mac's answers, a lost one sent again, twice.
  From a window: the Desktop, then that step if it is needed.
- **What stays.** With one of the Mac's screens showing, nothing is asked. Virtual, while the Virtual Desktop shows, asks for
  nothing: it is there. A Mac without one, or with one stop, is as before.
- **Start on the Virtual Desktop.** With that switch on, a tap that makes the connection stays on the Virtual Desktop: that is where
  the person chose to start. With the session there already, the same tap goes to the main display. (`Pending.there`; a default for
  Noah to confirm.)
- The same rule serves every door: a widget, the Control Center button, the Macs under Sill's icon.

Verified and not verified: the pull request says. For Noah: with the Virtual Desktop showing, go to the Home Screen and tap Desktop.
