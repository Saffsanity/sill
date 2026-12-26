**The closed iPhone Duo sideways: only with the hinge down (2026-12-22, branch `cover-landscape` from test-build-071 at 2eb97483).**

Noah, 2026-12-22, with the cover screen of his iPhone Duo: "Is there a way to make it so landscape on the outer screen can
only be used in the orientation where the hinge is facing down? Like how the outer screen of the phone cant be used upside
down in portrait?"

- Which way is hinge down: Xcode 27.1's own 3D model of the Duo (DeviceKit's `V68.usdz`, in cm) has the hinge at x 0, the
  cover's lit area from 0.23 to 7.97 and its lens at 7.18, at the end the rear cameras are: upright the hinge is at the left
  edge, the lens at the top right (418 of 466 pt from the hinge, as iOS reports it: 418.2). A quarter turn to the left
  brings the lens to the top left and the hinge to the bottom: UIKit's `landscapeRight`, the way `duorig`'s closed-side and
  every cover mockup have it.
- The rule (`CoverTurning`, pure): on the cover, closed, with the switch on, the Info.plist's ways but `landscapeLeft`;
  everywhere else the Info.plist's. `CoverTurningKeeper` answers UIKit through the app delegate, so for every screen alike
  (the stream, the connect screen, Settings, the tour, sheets), and has it ask again when the hinge or the switch changes.
- Settings › Look on the Duo, under Around the Camera: Hinge Down When Sideways, on unless turned off.
- The first photos (15 on the agents' Duo, iOS 27.1, at 3595229a3) confirmed the way: at `landscapeRight` iOS reports the
  camera at the top left, at `landscapeLeft` at the bottom right. Turned with the hinge up, the running app stayed as it was
  from upright and from sideways; with the switch off it turned; the inner screen took all four ways. The allowed ways and
  the inner screen were pixel for pixel the base's (5 of 5).
- They also found a fault: the Duo closed while held with the hinge at the top came up with the hinge at the top and stayed.
  The hinge reads closed 0.13 s before the window leaves the inner screen, so the answer then was still the inner's; asked
  again on the cover UIKit got the cover's ways and turned nothing. Now the cover's ways are given from the moment the hinge
  closes (`closing`), and 0.3 s after the window has moved a scene that is still hinge up is asked upright
  (`requestGeometryUpdate`, `landing`). Upright, as when Sill is opened there: UIKit's own choice at launch.
- And a turn in front of you at launch: the hinge is first read 0.3 to 0.5 s after the start, until when Sill opened hinge up
  lay sideways. Until then a screen of 466×678 points counts as the closed cover.
- Opened again from there Sill, upright on the cover, comes up on the inner screen the way it was and turns to the hand
  0.25 s later (the simulator): the price of having been held upright, as any app iOS keeps from turning.
