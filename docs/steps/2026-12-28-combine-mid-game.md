**Combine Controllers turned on during a game disconnects no controller (2026-12-28, branch `combine-mid-game` from main at d46c44f).**

Noah, 2026-12-28, after hearing the wave's known defects: "Can you fix the issues in Wave 3 and Wave 4 that you described above after you
merge them?" This one is #675's: "With Combine Controllers just turned on during a game, the game sees its second controller disconnect."

**Cause.** On purpose, on the Mac: a list with `combined` had `GamepadHostPolicy` remove the device's other players at once, so that a game
is not left with a second controller nobody holds. That is right before a game and wrong in one. (An unplugged controller's player has been
kept, let go, since #651, for the very reason that a game must not see one go.)

**What changed**, in `GamepadHostPolicy` alone; the wire, the device and every word a person reads are as they were:
- Once anything on any of the device's players was pressed, tapped or moved since they were made (`Player.used`), a game may be running: the
  others are let go and kept at rest, as an unplugged controller's is. Turned off again, they are the same controllers as before.
- Nothing pressed yet: they go at once, as before, so a game started afterwards finds one controller.
- The one player is the first the device has, whichever slot that is in. Before, it was the player in slot 0: with the only controller in
  another slot the game's controller went and a new one came, and of two it could be the second that stayed.

**The cost:** turned on after a press, a game started later finds the resting controller as well, until the device disconnects from the
Mac. Nothing on it is ever pressed; a fifth controller takes its place.

**How a game is told apart from none:** by use, not by asking macOS who reads the controller. macOS's own controller service opens each one
whether a game runs or not, so its list of readers says nothing of a game.

Older Macs still disconnect it: the rule is the Mac's.

**Verified, not verified:** the pull request's description, and `Tests/checks/gamepad-host`.
