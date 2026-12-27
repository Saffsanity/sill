**A window that can't shrink fills the picture (2026-12-21, branch `fit-large-windows` from main at 43765e5, on `fix-071-community` (#538) and pull request #385).**
Issue #518; Noah, 2026-12-15, in his list for this release: "Fill the picture when an app can't shrink".

- **What was wrong.** The stage asks a picked window for the picture's size. An app with a larger least size takes that
  instead (Notes 709×340 for an iPhone's 377×340), the stream comes in that shape, and the device draws it whole with black
  bars: half the picture for Notes, 80 % for a terminal, each app another height.
- **What it does now.** Fill the Picture: the app is asked once more, for the smallest size of the picture's shape that holds
  the size it insists on (709×640). The bars become more of the app. The text keeps the size it had, since the picture was
  drawn at that scale with the bars too: the stage-fill check holds that for 20,000 random apps.
- **Whose.** conradwhitmore's #385 found the size (`VirtualDisplaySize.aspectSize`) and the one correction; its commit is in
  this branch. Evaluated on 2026-11-29 (his wait of 200 ms after every move slowed every pick; retries took a late app for
  a refusing one), so its wait and its retries are not here: StageFill decides, on #497's placement (in #538).
- **StageFill**, pure: the picture's size first; an answer larger than that is the app's least, and the filled size round it
  is asked, once more if it did not come. A window that kept its size is at its least already or slow to answer, which look
  alike, so it is asked for the filled size round the one it kept first; if it takes that it answers the picture's size with
  its real least, and if it keeps its size through both, the picture's size is the last word, so a late app ends where it
  did before. At most five asks, two for nearly every window. One new display at most, never for that probe; the display is
  made with room for a least size of up to 800×600, so a phone's rarely needs another (`room`).
- **An app that does not keep the size** (`StageFill.Hold`): the stream restarts for a window that sized itself, so it would
  be filled, lost and restarted every two seconds; after two losses within five seconds each it is left alone.
- **Without the virtual display** the same rule sizes the window on the Mac's own screen, within its visible area
  (`StreamCoordinator.fitToViewport`); it goes home as any fitted window does.
- **The switch**, on by default: Settings › Displays, "Fill the picture", under Stream from a virtual display; a device's
  Settings, "Fill the Picture", under Virtual Display (no row for a Mac without it: `fillPicture`, optional, in kinds 16 and
  17; any device sets it, as Virtual Display); the CLI's `--no-fill-picture`. A change sizes the window streaming again.
- **Beside it.** #477's window case (a window that stops at the height of the Mac's own screen) is another fault, the size
  asked before the window was on Sill's display: #497, in #538, moves it there first. Its Desktop case is a mirrored
  display in its own shape. #519 (the picture over the trackpad's place while the keyboard is hidden) is the device's
  layout. None of these is this change.
- **Not filled:** a window that cannot grow (System Settings, 740 points wide, on an iPad): filling the picture with it would
  show a third less of it, larger. A question for Noah, not a fault.
- **Checks.** `stage-fill` (new): the rule against apps on a simulated clock with the stage's real wait. `capture-scale`:
  #385's cases, tightened, with mutants. `compatibility`, `ledger`, `away-quality`: the setting.
- **Never run:** a real window on a real virtual display (agents make none on this Mac). Noah's steps are in the pull request.
