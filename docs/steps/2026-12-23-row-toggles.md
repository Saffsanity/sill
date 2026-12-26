**Mic, Camera and Flip in the key row, and iOS's own dots in place of Sill's signs (2026-12-23, branch `row-toggles` from `test-build-071-fixes` at f0c379db0, with #594 merged; PR #618 into `test-build-071`).**

Noah, 2026-12-23, after the fixes build on his iPhone Duo: "I do want to get rid of the Microphone icon on the bottom, seems
like clutter to me … add a mic toggle to the command row (not the menu row) if Microphone is turned on, same with Sill Camera.
Scrollable and snappable the same way the arrow keys and f1-f12 work." After the mockups: "Put the icons right after shift. On
the Duo's cover both are then in view without sliding. I dont want a symbol as iOS will already have a symbol. The dots should
show sideways."

- **The two keys** (`PhoneKeyRow.Toggle`, `ShareKeys`): this device's Share Microphone and Share Camera, a symbol over its word,
  lit like a latched modifier while on. Each is in the row only while the Mac takes it: its own switch on, set up there, this
  device paired (`MicrophonePolicy.offersKey`, `CameraPolicy.offersKey`), whether shared now or not. A tap turns the switch as
  Settings does, sends no key and spends no latched modifier; where iOS refuses the microphone or the camera, Settings opens at
  that row, where Open Settings is. No colour for "in use": that is iOS's dot.
- **Where**: right after shift, before the arrows, on every screen (Noah: "the location of the arrow keys and the toggles changes on
  inner vs outer screen right now"). The halves' one line (`PhoneKeyRow.halves`, `Pinned`): Keyboard, which is nowhere else there,
  stands still at the end, and the rest slides beside it. An iPad window narrower than 600 pt has two lines: in the first.
  - The Duo's cover (8 keys): esc to shift, Mic, Camera; Flip, and the arrows if on, one slide on. Nine would be 41.6 pt each.
  - The Duo's inner display upright (14): esc to shift, Mic, Camera, Flip, the four arrows, Keyboard, 41.1 pt each and 5 apart
    (46.1 and 8 without the three). Spotlight, there while the Desktop streams, is one slide on; F1 to F12 the next. At 44 pt →
    alone would have been out of sight.
  - Most iPhones (7): Mic at rest, Camera and Flip one slide on; an SE (6): all three one slide on. An iPad: all in view from
    a row of 670 pt up, 8 pt apart as before where there is room.
- **Flip** (`Toggle.flip`; Noah, the same night: "it would be nice if a camera flip front/back toggle was added to the command
  bar alongside the camera on/off toggle and mic toggle"): right beside Camera, wherever Camera is. A tap is `flipCamera`: Settings'
  own Camera: Front | Back (`Sill.cameraPosition`), the other one, for every window; a button, never lit; VoiceOver says the camera
  it changes to. It mirrors nothing. While Share Camera is off it is greyed out, as Aa is, and takes no tap (Noah: "Instead of the
  flip toggle disappearing when camera is deactivated, just grey it out?"); VoiceOver says dimmed, and "Turn on Share Camera to
  switch cameras." So no tap changes which keys the row has, and the rule that kept Camera in view as Flip came and went
  (`Strip.settled`) is gone. Only the Mac's own switches change the row now; it then goes to the rest nearest to where it stood.
- **Mirror Camera** (Noah, the same night: "Also add the ability to flip the cameras image off by default as a toggle in
  settings"): a switch in Settings › Sound, Camera and Microphone, under Camera: Front | Back while Share Camera is on; off,
  remembered, this device's own (`Sill.cameraMirrored`); either camera. No key in the row. Its name is iOS's own way of saying
  it (Mirror Front Camera): "Flip" is the front and back key's word, and "Picture" in Settings is the Mac's. It sets the capture
  connection's mirroring (`CameraPolicy.turn`), nothing on the wire, nothing on the Mac. Turned while the camera runs, that
  alone is set: the same format, encoder and epoch, no keyframe. iOS builds its capture's pipeline again for it, so a picture
  or a few may be missing there. The angle stays iOS's: the data output turns the picture, then mirrors what comes out.
  docs/camera-plan.md §24.6.
- **For the order and widths Noah wants later**: a row is one ordered list of groups; its caps, its rests and VoiceOver's
  actions all follow from the list, and no index is written down. Another order is another list; widths would go in `Strip`.
- **The signs are gone**: the orange Microphone, the Camera strip with Stop, Full Screen's camera symbol, "Camera Paused".
  `LiveSigns` is `ChipCorner` now (only how far a chip keeps from the recording's light). Stopping the camera with no key row
  on screen is Settings › Share Camera.
- **iOS's dots** show with the status bar hidden: Noah's sixteen screenshots of his Duo (docs/iphone-duo-plan.md). So Sill hides
  the bar exactly as before this branch, on the Duo's inner display in every pose and in Full Screen, whatever runs. Tried first and
  taken out the same night: leaving the bar shown while either ran; it brought the clock over the picture and the picture's
  jump as the camera stopped.
- **The bar parts around iOS's pill** (`SystemDots.partsBar`, `BarParting`): only while the front camera runs on the inner display held
  sideways, open flat or half folded, and the bar shows. Noah, of the first cut (48695a95c): "The icons moved for the camera (good) but
  this should only happen when the camera is on the inside screen in landscape (and it is happening when the rear camera is in
  use, bad)". The pill stands in the row as one more button: the bar's own gap, 12 pt, between it and Spotlight, and between it and the
  Desktop button; Settings 12 after that. Everything before it moves 126 pt left, the thumbnails' room 361 to 235 pt; Desktop and
  Settings move 52 pt left, and that room is after Settings, at the bar's end. (Until bab4e72a7 those two stayed at the bar's end, 64 pt after the
  pill and Spotlight 8 before it. Noah, on his Duo: "moves the desktop and settings too far to the right (too much white space)".) "Front" is iOS's virtual
  front camera: the inner display's while the Duo is open, the cover's while it is closed, where no bar parts.
- **The cover's picture keeps clear of iOS's disc** (`SystemDots.disc`, `CameraCorner.disc`, `discInset`): while the microphone or a camera runs
  and the Duo is closed. Noah: "The outer screen you should avoid it when it is shown. Make the picture smaller so that it doesn't
  overlap in portrait and landscape." The disc reaches 2.14 lens radii down from the lens's centre (measured: iOS does not report it),
  the picture keeps 4 pt from it. In Full Screen it goes from 74.3 to 91.4 pt down (a Virtual Desktop's picture 0.972 of its size upright,
  0.957 sideways); sideways under the bar from 78 to 91.4 (0.966); upright with the controls it is beside the disc and stays. A picture
  the disc does not reach stays as it is. Never on the inner display (Noah: "you should not avoid the camera pill on the inner
  screen").
- **The Virtual Desktop keeps its size meanwhile**: the Mac is told the panel as without the disc, so its windows are not laid out again
  and the stream does not restart each time an app listens; the picture is scaled by 3 to 4 percent instead, a little softer than pixel
  for pixel. Resizing it would keep it sharp (`full-side-resized`, `full-up-resized` in the photos).
- **One move each way** (`DotLinger`): as either starts, and 2 s after it stopped, when iOS's own has gone; stopping and starting again
  within that moves nothing. At once under Reduce Motion.
- **The black band of Full Screen on the cover sideways** is its rule, not the strip: Noah, 2026-12-21, "use all available area as
  long as you're not cutting it away with the camera hole", and of the Virtual Desktop there "closer to the 16 by 9 image". So the picture
  has the whole width, 678 pt, from 8 pt under the lens (74.3) down. Going to the edge beside the camera (the rule of 2026-12-20) is
  the picture's under the bar, where the bar fills that band. Beside the camera in Full Screen it would be 604 by 466, taller than
  16:9, with the black in a column at the camera's side instead.
- **App Review 2.5.14** (a clear sign while recording) rests on iOS's dot now.
- Merging #594: conflicts in PortraitStreamScreen, HostSettingsPanel, SettingsMenus, the settings-menus check and LAYOUT.md, both
  sides kept (Function Keys right after Arrow Keys, then Keyboard When Apps Opens).

Verified: the whole iOS app type-checks, Debug and Release; `phone-key-row` 162 lines (19,884 of the halves' rows, 20,000 random rows
and slides) and the 41 mutants of what changed last (two survived first: a group's own count and order, now checked); Mirror Camera's rule in `camera`, on a stand-in for the capture connection
written from Apple's headers. `system-dots` 379 checks, all 38 mutants
caught (one per case in which the bar must stand still); `camera-corner` 1,223, the disc's 14 mutants caught. Queued as this was written: `run-all`, all the mutants, the photos (`row-toggles-duo.cases`).

Not verified: any of it on the Duo since the parting's condition and the disc's rule were written. How long iOS keeps its dot after
the microphone or the camera stops (2 s is assumed). The disc with the cover the other way round (room is kept above and below
the lens). A small picture pinched larger under the bar can reach under the disc. Mirror Camera and Flip on a real
camera: Apple's headers do not say in so many words that the turn comes before the mirroring; if it does not, a phone held upright
sends a picture on its head with Mirror Camera on, and the angle's opposite is the fix (one line in `CameraPolicy.turn`).

GitHub's run failed on two checks that came with the base, `mac-ethernet` (it did not compile without FrameCushion.swift) and
`recording` (the keyboard's development record named Documents itself). Both were already fixed in 7619cda23, cherry-picked here.
