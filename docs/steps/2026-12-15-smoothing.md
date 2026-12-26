# Picture Smoothing on the device, built on addhumal's #107 (2026-12-15, branch `smoothing` from main at 43765e5)

Noah's 0.8.0 list, 2026-12-15: "Picture smoothing". The ask is issue #106; addhumal's pull request #107 built it
(Settings › This iPad › Picture Smoothing: Automatic, None, Low, Medium, High) and had fallen behind main since
2026-10-27. Noah's rule is to build on a sound community pull request, so #107's head (3f7d180d) is merged here,
with credit, and brought to main.

## What it does

- A row in Settings, This iPad (This iPhone), after Picture in Picture: Picture Smoothing, a menu of five.
  Automatic, the default, is the system's video layer exactly as before. None draws the nearest pixel (crisp),
  Low bilinear, Medium Catmull-Rom bicubic, High Lanczos-3, widened when the picture is shrunk so fine detail
  averages instead of shimmering. The device's own, stored as `Sill.pictureSmoothing`, never sent: no wire change.
- Every level but Automatic decodes the stream with VideoToolbox and draws it with Metal in two passes
  (`MetalStreamRenderer`, `StreamShader`), over the system's layer and under the pointer sprite.

## #107 judged against main, and what changed

Sound: the kernels, the reference resampler, the two-pass shader and the GPU check that holds the shader to the
reference pixel for pixel. Changed, because main moved or because the project's rules ask it:

1. Latency. #107 decoded each frame synchronously on the client's network queue and drew there, so input sends
   and pings waited behind every decode, and `nextDrawable()` could block that queue for up to a second. Now the
   frame is handed to VideoToolbox asynchronously, the decoded frame is drawn on the renderer's own queue, the
   newest only (a frame decoded while another waits replaces it), with two drawables, not three: a frame waits
   for the screen one refresh at most. The network queue never waits.
2. Picture in Picture (#291) shows the system's layer, which #107 fed nothing: PiP would have opened black.
   `PictureSmoothing.route`: while PiP is offered both are fed (a second hardware decode, only for someone with
   both PiP and a level on), while PiP shows the system's layer alone; a path that starts being fed starts at a
   keyframe (KeyframeRecovery asks), one that stops needs none, so PiP's start never holds its picture back.
3. A locked Mac's `blank()` removed the system layer's picture only; the Metal picture stayed up. Now blanked.
4. Pinch zoom (StreamZoom, `.scaleEffect` on the whole view) stretched a pane-sized drawable: zoomed, every level
   was blurrier than Automatic and None was not crisp. `PictureSmoothing.plan`: zoomed, the layer is only the
   part that shows and its drawable as many pixels as the pane, so the filter scales the picture to its zoomed
   size (5× None shows square pixels); unzoomed, the picture's edges fall on whole pixels, so a picture as large
   as its pixels (an iPhone's pixel-for-pixel Virtual Desktop, PictureFit) is copied one for one, never blurred.
5. Main's `videoRect` takes the screen's scale (PictureFit's one-for-one case); `framebufferOnly` is back on
   (#107 turned it off for `drawHierarchy` snapshots, which main no longer takes of the picture: tile previews
   decode keyframes themselves, KeyframePicture); the colour space is read again for each stream.
6. Every window: the level is the device's, so a change in one window's Settings reaches every window's client
   (`PictureSmoothing.changed`).
7. Words: no other product is named; the footnote in plain words.

Not affected: recording (StreamRecorder writes the compressed frames, never re-encoded); HDR and wide colour (the
host sends 8-bit sRGB, so BGRA loses nothing); the Duo's layouts (the renderer follows the view's bounds and
PictureFit like the pointer sprite).

## Costs, as far as they can be judged here

- Latency: the decode is the same hardware decoder; the two passes are a few milliseconds of GPU at most; the
  drawable queue is two deep. Not measured: no device here.
- Battery and heat: one more full-screen read and write per frame (the intermediate texture), each output pixel
  weighing 1 (None) to about 7 (High, shrinking a little) source pixels per pass, with a sine per tap for High.
  Not measured.
- 120 Hz: frames are presented as they come; whether ProMotion keeps 120 Hz for a CAMetalLayer presented from a
  background queue is for Noah's try.

## Verified

- `Tests/checks/picture-smoothing` on this Mac, its GPU included: 97 model checks and 70 GPU checks pass (the
  shader against the reference for every filter, both axes, growing, shrinking and 1:1, and both passes where a
  zoomed plan puts them); 32 of 32 mutants caught (#107's 19, 13 for the route and the plan). `repo-rules`: 13 of 13.
- The iOS build and every pure check: CI on the pull request (#544).

## Not verified (no device here; the simulator cannot judge sharpness or frame time)

- Sharpness, frame rate, latency and warmth on a device; PiP's start with a level on; the iOS build itself is CI's.

## polish-071 (2026-12-16): a change of Picture Smoothing keeps the picture

Switching between Automatic and a level showed black for up to 2 s: the path that took over waited for the next
keyframe while the one that stopped was cleared at once. Now the picture on screen stays until the new path has a
frame (PictureSmoothing.handover): to a level, the system layer's last picture stays (not flushed) and Sill's
renderer's layer is hidden until its first frame is drawn (MetalStreamRenderer.onFirstDraw); to Automatic, the
renderer's layer stays with its last frame until the system's layer takes its keyframe, and is cleared then. A lock
blanks a kept picture too; a session's end clears it. picture-smoothing: the handover over every pair of routes, four
mutants. Not seen on a device here: Noah's try.


## main merged (2026-12-23)

main at 0c776bc5e (#546, #613, #540). One conflict, `HostSettingsPanel.swift`: main split `thisDevice` into parts
(#613), so Picture Smoothing's row is the end of `thisDevice1`, still right after Picture in Picture. Nothing a
person sees changed. The iOS build and picture-smoothing's 106 and 70 checks pass.

## main merged (2026-12-24)

main at c325b0cff, the tree for 0.7.1, which holds every commit of this branch but its merges. One conflict,
`HostSettingsPanel.swift`, between this branch's merge of 12-23 and main's later parts of the same pane: main's side,
which has Picture Smoothing's row where it stands now. All that is left on this branch beside main is these notes.
