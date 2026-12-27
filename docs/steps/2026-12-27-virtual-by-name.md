**The Virtual Desktop by name, from any display (2026-12-27, branch `virtual-by-name` from main at 8a56543).**
Noah, of a widget's Virtual: it "only shows the virtual desktop if it is the next one in line in the button … so only works from
Desktop 2". The Mac's half; the devices' is on `widgets-build` (#710), which has this branch merged.

- **What happened, from Sill.log of that morning and the code.** A quick launch steps with the Desktop button's kind 47 until the
  Virtual Desktop shows, each step after the Mac showed the last. From display 1, his 75 Hz screen, the first step was lost: the
  Desktop starts at 60 fps before the display's rate is known and starts again at 75 (06:47:29.204 and 29.374, 33.746 and
  33.914), the step comes a few milliseconds after the first start, and `nextDesktopDisplay` drops one that comes while the
  picture changes (`!switching`), without a line. The device then waited for a list, and none comes for a step that was
  dropped. Display 2 is a 60 Hz screen: no second start, and the one step from there is the Virtual Desktop's.
- **Now.** Kind 47 may name the stop, `{"stop":"virtual"}`, only to a host that says `desktopByName`. `showVirtualDesktop` waits
  for a change under way (5 s at most) and judges after it: shown already, nothing; else there from any stop or window, its
  display made if need be, what shows staying until it may be (3 s after it went, found by the gate: the main display came in
  between); a tap meanwhile wins; none on this Mac, the Desktop. The hello's `desktopStart` 2 is a quick launch's: it starts there
  whatever stop still stands (1, the switch, still gives way to a stop chosen in the last 30 s).
- **Left alone.** The Desktop button: an empty kind 47 steps as before, and one that comes as the picture changes is still dropped
  (Noah: "Desktop" "is fine"). A widget with an older Mac repeats a step it was not shown.
