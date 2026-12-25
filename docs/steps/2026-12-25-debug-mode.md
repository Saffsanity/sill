**Debug Mode: the orange line leaves Stats for Nerds (2026-12-25, branch `debug-mode` from main at e3e0421).**

Noah, 2026-12-25: "I'm still seeing that orange text at the bottom on main when I have Stats for Nerds on. This seems a
step above that, more like a debug mode. Is there any way we can remove that and just have a debug mode that has even
more information than Stats for Nerds with that orange text? I'm happy with all the stuff that's already in Stats for
Nerds."

The line is `MoveCountLine` (MoveCount.swift): how many frames a second Sill's own animations draw. All of that file is
`#if DEBUG`, so TestFlight and App Store builds never had it.

What it does now:
- Stats for Nerds no longer shows it, and is otherwise as it was: its rows, words and check are untouched.
- "Debug Mode", a switch in Settings, Picture and Display, right under Stats for Nerds, off unless turned on, in Debug
  builds alone (`DebugMode`, key `debugMode`). On, the line shows. `-SillMoveFrames 1` still shows it by itself, and
  under the harness's layouts (`-SillLayout`) only that argument does, as before.
- The switch is inside Stats for Nerds' own row view under `#if DEBUG`, not a row of `SettingsMenus`, so the rows' model
  and `Tests/checks/settings-menus` are as they were. `Tests/checks/full-rate/rules.py` takes the DEBUG parts out of
  every file of iOSClient and fails if a word of Debug Mode is left.

The first version shows the line alone. What a Debug build has already worked out and could show too, for Noah to pick from:
- for the last move, Sill's work for one frame (typical, worst) and the longest gap (`MoveCount.end`): nothing more to work out;
- for the last tap, how long until the first frame moved (`Moves.takeSteps`): nothing more;
- why the last keyframe was asked for (StreamClient, "keyframe:"): one text kept at each ask, which is rare;
- when the keyboard last came up and what asked for it (`KeyboardGhostProbe`, "keyboard: show"): the same. Its probe of
  the keyboard's layers reads them every frame for 0.6 s, so it stays behind its own argument.
The `-SillHUD` readout and FrameClock's figures are in Stats for Nerds already.

Verified: full-rate (57, and its rules 42 of 42, four of them new), settings-menus (432), stats-for-nerds (310) and
repo-rules (13 of 13) pass; both changed Swift files parse with and without DEBUG.

Not verified: nothing was built (Noah was testing on this Mac), so a type error is possible until GitHub or a build says
otherwise. Not run: the seven new mutants of full-rate (`Tests/checks/full-rate/mutants.py rules`, seconds). No photo:
Picture and Display's page is one row longer in a Debug build, so its photos (`settings-menus-duo.cases`) change.
