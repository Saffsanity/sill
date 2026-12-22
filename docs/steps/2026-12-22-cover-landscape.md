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
