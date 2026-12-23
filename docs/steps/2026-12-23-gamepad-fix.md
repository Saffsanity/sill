**The game controllers' first real try on Noah's Mac: six fixes (2026-12-23, branch `gamepad-fix` from
test-build-071-fixes at f0c379d).** Noah, 2026-12-23, his iPhone Duo with the Touch Controller and with an Xbox controller,
the first evening a build carried Apple's HID Virtual Device entitlement: "Right now for the virtual controller, LB maps to
the menu button and the menu button maps to LB. The joysticks and dpads can't be held down and the joysticks dont have
sensitivity it seems. The DPAD is awful, make it shaped like an Xbox DPAD with 8 directions. Also add L3 and R3 buttons. Same
applies to a regular controller."

## The causes

What his Mac wrote that evening (Sill.log, macOS's log, the launcher's and the game's own), read afterwards: macOS's Game
Controller framework let Sill's controller go at once (its list has only vendors and products it knows), the launcher listed
it as an unknown joystick, and the game took its buttons and axes by place. docs/game-controller-plan.md §3a has it in full.

1. **LB and the menu button:** `PadReports.buttonOrder` had LB fifth and View tenth; a reader by place has View fifth and LB
   tenth. Each arrived as the other. (Of the two small buttons he calls "menu", it is View that trades with LB; Menu itself
   came out as R3.)
2. **Held:** no state was lost on the way: his log has the beats of held states for seconds on end and never the watchdog's
   line, and the check holds a stick, the D-pad, a button and a trigger for 20 s. What the game had was a left trigger on
   the right stick's x, which reads that stick as pushed fully left while the trigger is at rest, and the right stick on the y and the
   trigger. That a game which waits for a stick to come back never repeats is the likely rest of it; **not proven**: only
   his next try can. Fixed beside it: every second beat of a held state was skipped (2 a second in his log for 4), half the
   way to the Mac's watchdog; and on the Touch Controller a D-pad direction at the edge of the middle or on a line flickered.
3. **Sensitivity:** the sticks' values were whole all the way to the Mac's report (checked in hundredths); but the hat's
   physical range, 0 to 315 degrees, stood over the sticks and triggers too in the descriptor, the right stick was on other
   axes (above), and on the Touch Controller a thumb landing a little off the cap's middle was a push at once.
4. **The D-pad:** drawn small, a thin cross on a disc.
5. **L3, R3:** read from a real controller and sent, but the Mac's report had them where Menu and L3 are; on the Touch
   Controller only an unmarked quick tap on a stick.
6. **A regular controller:** 1, 2, 3 and 5 were all in the Mac's report, which both share; so are the fixes.

## What changed

- `PadReports`: the order of buttons and axes, the triggers 0 at rest in the middle of a signed axis, the hat's range its own;
  version 2 (`kIOHIDVersionNumberKey`), so a map made for the old places is not used for these. Still 17 bytes, still Sill's
  own identity. The wire is as it was: an older device gets the fix from the Mac alone.
- `GamepadPolicy.heartbeatSlack`: no beat skipped.
- `TouchPadLayout`, `TouchPadView`: the D-pad, the sticks' feel, L3 and R3 (docs/game-controller-plan.md §10). A touch between two
  controls goes to the one whose edge is nearer (its centre before: a stick lost its rim to a small neighbour).
- `PadWatch`: `defaults write me.saffer.sill.mac SillControllerLog -bool true` and Sill's log names each element as it
  changes. Off unless set, nothing while the Mac is locked.
- `make-app.sh` asks for `com.apple.developer.hid.virtual.device` where the profile grants it (cherry-picked, 61dc2de25).
- Settings › Permissions: unchanged. macOS asked for nothing when the controller was made, so there is no approval to show;
  the row reads "Allowed" on a build with the entitlement, and the switch's warning in Streaming is gone there.

## The open question: decision 4, now with its answer from a Mac

Under Sill's own identity, games on macOS's framework do not see the controller and launchers want it set up by hand. An identity
they know would make it work everywhere at once; it would be another company's vendor and product numbers. The plan keeps
that for Noah, and nothing of it is built.

## Verified (2026-12-23, this Mac; no controller made, nothing posted, no built app run)

- `gamepad-host`, 1,380 checks: every button, direction, stick and trigger through the wire, the rules and the report, read back
  by place under its own name; a hold of 20 s as one report; the log's lines. `gamepad`, 1,186,036 checks: L3 and R3 in every
  real area and size, no stick smaller than before; the D-pad round and held; the sticks' steps. permission-rows, repo-rules.
- The iOS app (but for `Thanks`, which its build generates) and SillHostCore type-check. Every mutant's pattern is found once.
- How an engine reads a controller it has no map for: its public source and its joystick library's.

Queued then, results to be added here: the release build, `Scripts/pad-check/live.py` (its own copy of the report's layout changed
with it), the mutants of both checks that this touches, the photos (touch-controller-duo.cases), CI on #620.

## Not verified

- The new report as a controller macOS made: Noah's to try, with `SillControllerLog` on. Whether a held stick and D-pad repeat in
  his game, above all: the cause given for that is the likely one, not a proven one.
- Real thumbs on the D-pad, L3 and R3, and the slide from L3 onto the stick.
