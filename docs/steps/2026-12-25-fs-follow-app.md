**The device follows when a full-screen app brings another full-screen app forward (2026-12-25, branch `fs-follow-app` from main at e3e0421).**

Noah, streaming Steam Big Picture from the Mac's full screen: "clicking the resume button in Steam big picture mode doesn't
bring you back to the game." Asked "when a full-screen app brings another app forward, should the device follow? I suggest yes, but
only within a few seconds of your own tap, key or button press, and only if the other app is full screen on the same display", he
said yes. His log of that night shows no sign that the game came forward on the Mac at all, so this rule is one half; the other
(Steam or macOS showing the game) is his to try.

- **The rule** (`FullScreenPick.Handover`, pure). A window streams as it is from the Mac's full screen, and its Space shows no more.
  In its place, on the same display, is another app's window in full screen. A device's last tap or click, key, text or controller
  button was at most **4 s** before the look that found it. Then that window streams, as after a pick. Any device's input counts:
  they share the one stream. Moves, scrolls and sticks do not count. 4 s: an app's own moment, macOS's slide of 0.7 s, and in the
  CLI looks up to 2 s apart (Sill.app looks as soon as a Space changes).
- **Otherwise nothing changes**: the device stays on what it picked, its window alone while another Space shows. One line says why,
  once for each time the Mac leaves the app.
- **A desktop on the way** (a game that starts opens its window there first) is waited through for 4 s; after that the app counts as left.
- **Two side by side**: the one in front, else the larger. **An untitled window** is followed only at its second look: macOS shows one
  of its own for a moment as a window leaves full screen (found for #649), and a capture of it never starts.
- **Nothing is raised.** A pick raises, the Virtual Desktop never raises by itself, interaction activates: here the Mac's own apps
  moved the Mac, and the stream goes where it went (`select` without `bringForward`). The Desktop button still goes back to the
  desktop from before the first app (`openingFullScreen`, as at a pick).
- **Going back**: the other app's window closes: the device goes to the Desktop, as for any closed window; it leaves full
  screen: it streams on as an ordinary window (with #649, without the fall to the Desktop during the slide). If it brings the first
  app forward itself while its window is still open, within 4 s of an input, the same rule goes back.
- **The switch**: "Follow apps in full screen", Settings › Displays, under Fill the picture; on (`HostConfig.followsFullScreenApps`). The
  Mac's alone, nothing on the wire. "When you tap, type or press a button in a full-screen app and another full-screen app comes
  forward, your device shows that app."
- **Input** is noted on its way to the stream (`notePress`), a controller's in `PadHub` (`lastPress`,
  `GamepadHostPolicy.presses`): a button, the D-pad or a trigger newly pressed.
- **Not while Sill moves the Mac itself**: the Desktop button's way back, a held thumbnail's button of a window in another Space.
- **With the open branches** (`git merge-tree`): clean with `fullscreen-exit` (#649), `fullscreen-shown` (#639) and `fs-bring-full`.
- **From main, not from #649**: the line "… is where window … was; not followed as its next tab unless it stays" is about the same
  app's windows; this rule is about another app's and needs none of it.

**Known**: a key that itself changes the Space (⌘-Tab, Control-arrow from a hardware keyboard) is a key, so the device follows there
too. A game that takes longer than 4 s to reach full screen after the last press is not followed. A second tap in the moment
between the Mac's change and Sill's look still brings the first app back, as any tap on what streams does.

**Verified** (2026-12-25, with main at ca88bff merged in): the release build of the host and Sill.app; `full-screen-windows` (703,892),
`gamepad-host`, `source-change`, `away-quality`, `desktop-return` and `repo-rules` pass; every mutant caught: 118 of `full-screen-windows`,
17 of `source-change`, 180 of `away-quality`, the 40 of `gamepad-host` in `GamepadHostPolicy`. H8 was missed at first: no row had the watched
app come back to the screen after an untitled window, or after a judgement; two rows and H8b added. Displays' new switch looked at in
a preview. **Not verified**: the follow itself, which only a real Mac shows.
