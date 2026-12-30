**The controls pushed away: a handle on their edge, swiped or tapped, is the quick way into Full Screen (2026-12-29, branch `push-controls-away` from main at cde2541, PR #816).**

The goal: people go in and out of Full Screen all the time, so going in should be as quick as coming out. Coming out is one swipe; going in was
Settings, then its row, each time (#519: "a trip through Settings each time"). Full Screen itself is as it was; this is only a quicker way in.

#279 asked for a swipe that hides the controls "right where I am, without going to Settings", its open question "Which swipe, and where it
starts." The first build's flick started at the picture's edge, where every touch is the Mac's, and hid 6 strokes of 38 (docs/full-screen-plan.md,
"Noah's device test"). This one starts on Sill's own controls, so there is nothing to tell apart. #302 (addhumal) had that idea first, with its
own hidden state; it was closed when Full Screen came in #360.

- **What it does** (`PushAway`, FullScreenPolicy.swift). A sheet's grabber stands on the edge between the controls and the picture. Swiped, the
  controls go with the finger off the edge they sit by, the bar on its side up, the controls under an upright picture down, and the picture
  grows into the room they leave; let go early, they come back. Tapped, they go by themselves. The way back is the swipe in, as before.
- **Where it starts**: the handle, the bar on its side, a phone's row 1 and its thumbnails, the wider window bar. Not the key row or the
  trackpad. A finger along the row scrolls the thumbnails as before, and a button the push starts on is let go of.
- **Nothing on screen while hidden**, and no handle where Full Screen would not hide the controls: something open over the picture, nothing
  streaming, a window that does not fill the screen, and upright while a keyboard is up.
- **How it moves.** The mirror of the swipe in: until the controls are off the screen nothing is laid out anew (`PushedControls`,
  `PushedPicture`: an offset and a scale), and the Mac is told of the new room once, at the end. The picture is then where Full Screen draws it,
  to the point, so the layouts change places unseen. Under Reduce Motion the controls stand until the lift, then fade as from Settings.
- **The iPhone Duo**: the controls go the same way, and its picture follows them after, as from Settings: its rooms round the camera are not
  one rectangle.
- **No new words**: to VoiceOver the handle is a button, "Full Screen", with the Settings row's own hint.
- **Tried first and dropped**: touch and hold on Settings (2026-12-29). It worked, and nobody would find it.
- **Checked**: `full-screen` (`PushAway`'s rules, and the picture's way from its pane to Full Screen's place for a wide, a tall and an unknown
  video; 122 of 122 mutants), and the other checks that read what changed.
- **In the app** (the mock Mac, `-SillLayout device`, iOS 26.5 simulators, built with Xcode 27.2). An iPhone 14, filmed and read frame by
  frame: upright and on its side the controls and the picture move together, and nothing jumps as Full Screen's layout takes over; a push that
  starts on Settings or Keyboard opens neither; a slow 40 pt comes back; along the thumbnails scrolls them; a tap on Settings opens it. An iPad
  mini, upright: the same swipe.
- **Under a finger**: an iPhone 13 (iOS 27.2.1) with Sill for Mac 0.7.1 (4087), in use by the person who asked for it: it feels great. Since then
  the handle on its side stands 9 pt lower, in the black between the bar and the picture: on the bar a thumbnail's badge scrolled under it (seen on
  an iPad mini).
- **Not tested**: the Duo, an iPad on its side, VoiceOver and Reduce Motion.
