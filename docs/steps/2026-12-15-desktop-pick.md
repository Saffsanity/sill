**Bring Windows to the Desktop: a window or app picked on a device comes to the Desktop it shows, filling it (2026-12-15, branch `desktop-pick` from main at 43765e5).**

Noah, 2026-12-15, whole: "I want to add a PR that adds a toggle to the iOS settings, where when toggled on, when you click
on an app in the Sill switcher, it moves it to the current selected Desktop (if it isnt on the current desktop already)
and focuses it (like how using the app button does for Sill virtual display). This toggle being on essentially
replaces/removes the virtual window feature. Also add another sub toggle that can be enabled if this is enabled to have
the app maximize (like double tapping top of window). Does that make sense?" On the six defaults put to him: "Those
defaults are good, go with them. Only thing is I want both toggles enabled by default, and for virtual desktop, if the
toggle is off, I want it to follow the behavior of all the other desktop screens where it then triggers a virtual window
instead of the current behavior that is being repurposed into this feature."

**What it does.** On the device, Settings, after the Mac's settings and their "Applies to every device" footnote: Bring
Windows to the Desktop (on by default) and, under it while it is on, Fill the Desktop (on by default), this device's own.
With it on, a tap on a window's thumbnail and an app picked from the Apps list (All apps and Open now) send kind 54 in
place of a pick or a launch: the Mac shows the Desktop this device last stepped to (its main display if it never
stepped; the Virtual Desktop included), moves the window there unless it is there already, brings its app to the front
and makes the window key. With Fill the Desktop on, it then fills that display's usable area (the menu bar and the Dock
left in view); one that cannot resize keeps the size it took, centred. With it off, every pick streams the window by
itself, on every Desktop, the Virtual Desktop included. Open Apps on the Virtual Desktop (#452) is repurposed into it: its
row is gone from Sill for Mac's Settings and from the device's Settings with a new Mac.

- **The rules**: `DesktopPick` (Sources/StreamProtocol: the device's switches, keys, `brings`, `offered`,
  `legacyOpensThere`, `seed`, the words of both apps, kind 54's `BringToDesktop`) and `DesktopBring` (Sources/SillHost:
  `launchRoute`, `target`, `choose`, `filled`, `centred`, `spot`, `bring`, the lines, TEST ONLY `TestApps.bringToDesktop`);
  Tests/checks/desktop-pick, 126 checks, 61 mutants.
- **The Mac**: the coordinator's section "Bring Windows to the Desktop" (`bringToDesktop`, `desktopTarget`, `bringNow`,
  `launchAsBefore`): the Desktop picked first when it does not show, then the window through the same
  `WindowSizer.DesktopWindows` the Virtual Desktop's windows use; an app with no window on screen has a minimized window
  brought back from the Dock (`WindowSizer.unminimize`), is unhidden, or is opened as a launch, and its first window is
  waited for (30 s, the waits #452 keeps, each with its Fill the Desktop in `bringFills`). A window moved to one of the
  Mac's displays stays where it was put; one moved to the Virtual Desktop keeps #452's home and goes back as it goes.
- **The device**: `StreamClient.pick(window:)`, `bringToDesktop(window:app:)`, `bringsToDesktop`; the bar's thumbnail tap
  and the Apps list (which closes at once, as #452's did); the hello's `desktopPick`; the switch's first value from kind
  16's `virtualDesktopApps` (`seed`); the panel's `bringWindowsRows`; DEBUG `-SillSettingsCase bringold`,
  `-SillSettingsScroll bring`, `-bringWindowsToDesktop 0`, `-bringWindowsFill 0`.

**The wire** (docs/COMPATIBILITY.md's rules; nothing new reaches a peer that did not say it takes it): kind 54 (51 is
#506's claim, 52 and 53 #486's), device → host, JSON `BringToDesktop` (`window` or `app`, `fill`), only to a host whose window list says
`desktopPick` 1; the window list's `desktopPick` (every list, a locked Mac's too; kind 54 is refused while locked, as a
launch); the hello's `desktopPick` 1, by which a host takes that device's launches (kind 7) as plain picks. Each pairing:
- **Sill 0.7.0 or 0.7.1 on the device, this Mac**: its hello says no `desktopPick`, so the Mac keeps Open Apps on the
  Virtual Desktop for it exactly as today, by the Mac's setting (no longer shown in Sill for Mac's Settings; its key,
  `-SillSetAfter`, the CLI's `--no-virtual-desktop-apps`, and the old device's own row still set it); it never sees
  `desktopPick` (JSONDecoder skips it) and sends no kind 54. Thumbnails stream alone, as today.
- **This device, a Mac on Sill 0.7.x (or older)**: no `desktopPick` in its list, so the two rows show dimmed with "Needs
  a newer Sill for Mac on ‹Mac›.", no kind 54 goes, and the device does what it does today with that Mac, its Open Apps
  on the Virtual Desktop row and its Apps list's way there included (`legacyOpensThere`).
- **This device, this Mac**: the device's switch decides; Open Apps on the Virtual Desktop never acts for it.
- Words for COMPATIBILITY.md once a public build carries them (proposed; not written there): "kind 54 (BringToDesktop)
  only to a host whose window list says `desktopPick` 1 or more; the hello's `desktopPick` 1 makes that device's kind 7 a
  plain pick on such a host, which keeps Open Apps on the Virtual Desktop for a device without it".

**Carried over**: the switch starts as the Mac's Open Apps on the Virtual Desktop was the first time a Mac says it (kind
16): a person who had turned that off finds Bring Windows to the Desktop off; anyone else finds it on. Turning it either
way makes it the person's. Fill the Desktop has nothing to carry over and starts on.

**Defaults taken for Noah to confirm:**
1. The rows' place (after the Mac's "Applies to every device…" footnote, before Send Audio), their names and footnotes.
2. One switch per device for every Mac (not per Mac).
3. Fill the Desktop fills a window already on that Desktop too (a pick there fills it).
4. A window in the Mac's own full screen, one Sill cannot move (a panel, no Accessibility window), one Accessibility
   refuses, or no Accessibility at all: it streams by itself as a pick does, one line in Sill.log.
5. Open now in the Apps list brings the app's main window (as #452), not the next of its windows as a pick cycled.
6. A minimized window comes back from the Dock (its main one first), a hidden app is shown again, else the app is opened;
   its first window is waited for 30 s.
7. The Virtual Desktop's stop not made within 4 s: the window streams by itself.
8. No switch on the Mac (there was none governing devices moving windows but the old one, which this replaces).
9. Kind 54 is not counted as "a person at the device" by DisplayWake, as a pick is not.

**Known visible defects:**
- The tour's What's New row for the Virtual Desktop still says "apps open there" from the Mac's old setting (TourPolicy,
  `virtualDesktopApps`): the tour is not this branch's; it is for the tour task after the merges.
- A not-running app's first window shows on its own display for up to about 2 s before it moves (#452's too).
- With a Mac whose old Open Apps on the Virtual Desktop was off, a device starts with Bring Windows to the Desktop off.

**Verified** (on this Mac; nothing opened an app, moved or raised a window, made a display or posted input):
- `swift build -c release`: 80 s.
- Checks: `desktop-pick` 126 passed (20,000 random windows: 10,719 moved, 6,630 there already, 6,079 filled, 1,967
  centred, 2,651 refused, 3,545 homes kept, 1,628 made to fit); `compatibility` 306; `vd-apps` 118; `lock-policy` 1,629;
  `pointer-control` 165; `repo-rules` 13 of 13.
- Mutants: `desktop-pick` 61 of 61 (58 of 61 at first: C1 did not compile, F2 and B3 lived; the check and C1 fixed, those
  three run again); `compatibility` the 7 this branch adds, 7 of 7 (its other 86 not run: only cases added, every pattern
  still found once, a parse-only count); `vd-apps` V1 and V3, 2 of 2 (the words' mutants left after V2 and V4 went with
  the Mac's row; its other 71 untouched, every pattern found once).
- Gates: `Scripts/desktop-check/bring.py` 17 of 17 (one test host: filled on the main display, moved at its share to a
  monitor's stop, refused and in full screen by itself, a closed app's first window filling the monitor, made to fit on
  the Virtual Desktop, a plain pick there for this device, Open Apps on the Virtual Desktop as before for a 0.7.x device,
  both back where they were as it goes, one stream per stop); `Scripts/desktop-check/apps.py` 25 of 25 (#452's, unchanged).

- The device's rows: harness photos of 6a79ef64 on the agents' Duo (iOS 27.1; `Scripts/harness-photos/desktop-pick-duo.cases`,
  7 cases: both on, Fill off, the switch off, a Mac on 0.7.x dimmed with its line and the old row, the Virtual Desktop's
  group without the old row, upright, the cover), the on, 0.7.x and cover photos looked at: as meant. The iOS app built
  for the simulator with them.

**Not verified, and why:**
- Anything on a real Mac: a real window moved, filled, centred, raised and made key through Accessibility on a real
  display, the Virtual Desktop made for it, a window back from the Dock, an app's Space. Only Noah: it moves his windows
  and needs a display made, which no agent may make.
- The device's taps (the harness never taps): compiled by CI and the harness build only.
- Sill for Mac's Settings › Displays without the old row and with the new footnote: compiled, no preview rendered from
  the bare SillMenuBar binary this time.
- No new macOS permission: the moves use Accessibility, which Sill for Mac already asks for and shows.

**Kind 54, not 52** (2026-12-15, later): on 2026-12-15 Noah asked the author of community pull request #486 (the Mac's
menu bar items) to move to kinds 52 and 53, so this branch's `bringToDesktop` moved from 52 to 54, with everything that
names it: the held-numbers list in StreamMessage.swift (52 and 53 now #486's, 55–59 free), the `compatibility` and
`pointer-control` checks (51, 52, 53 and 55 unknown to this build), the `compatibility` mutant (now "kind 54 as 52"),
`Scripts/sillclient.py`'s `--raw54` and `Scripts/desktop-check/bring.py`, the comments and docs. Nothing else changed.
docs/COMPATIBILITY.md names neither number yet (the words above are proposed for it).
GitHub's run on 7ad90a46 failed one check, `display-wake` ("every kind there is decided": 39, want 38): the new kind had
not been counted there. Now 39, with 54 not a person at the device, as a pick is not (the rule already said so). Local:
`swift build -c release`; the compatibility mutants of this branch 7 of 7; `Scripts/desktop-check/bring.py` 17 of 17;
`Tests/checks/run-all.sh` every check but display-wake, then display-wake (325) and repo-rules (13 of 13) after the fix.

**polish-071 (2026-12-16), the combined 0.7.1 tree's known defects.** What's New said apps open on the Virtual
Desktop (#452's way, which this replaced). With a Mac that takes Bring Windows to the Desktop, its Virtual Desktop
row now follows this device's switch (TourFeatures.bringWindows): on, "Tap Desktop to reach it; windows you pick come
there."; off, the Desktop alone. A Mac before it keeps the old row. tour: the cases, three mutants.

**polish-071: an app that was not running.** Its window showed on its own screen for about 2 s before it moved: its
first window was looked for only at the catalog's 2 s poll. Now an app opened or brought back for a device is looked
at every 0.1 s (DesktopBring.lookEvery, `looksAgain`; Accessibility's windows, `lookForBrought`) until its window is
brought or its 30 s wait ends, so the window shows there only as long as the launch takes to give it to
Accessibility. Not seen on a real Mac here (a test host's apps are said, not opened): Noah's try.

**2026-12-22: opening an app no longer holds up every device's input** (the review of the 0.7.1 host, its first finding;
the fix it wrote was on no branch until now). The 0.1 s looks above ran on the main thread and asked the launching app
over Accessibility, with a 1 s timeout, before the window server's list, which already said it had no window: a busy
launch held taps, typing and picks for up to a second at a time. Now:
- An app with no window on screen is not asked (`DesktopBring.onScreen`, in `WindowSizer.appWindows`, so for every caller:
  the result only ever held windows from that list).
- A look at a waited app gives it 0.2 s to answer (`lookTimeout`), and after one slow to answer the next look waits four
  times what the last took, a second at the most (`pause`): the review had the timeout, not the pause. A window found has
  0.5 s again for its move.
- `desktop-pick`: a launch of eight seconds, the rule before beside the new one: before, held a second at a time for most
  of it; now not at all until its window is there, and at most 0.2 s at a time, a fifth of it, with a splash up. Six mutants (K6
  to K11). Proven as a model and by reading: how long a real launching app holds the call was never measured.

**2026-12-23: the three known defects Noah wanted fixed before the merge ("Just fix them first please.").**
- *Input held up while an app opens.* The 0.2 s looks above still ran on the main thread, and so did a person's own pick
  (up to a second an ask, and an app picked again while it launched) and the look in the Dock (`unminimize`). Now every one is
  asked off it (`AppReach` in AppWindows.swift: picks one after the other, waited apps side by side; it refuses the main
  thread), and the window is moved and brought forward there too. A slow app has its whole second again, so one that needs
  more than 0.2 s is no longer brought late. `pause` is gone. For a device on Sill 0.7.x, Open Apps on the Virtual
  Desktop's look is off the main thread too; its move, of an app that has just answered, is where it was.
- *An app that was not running showed on its own screen for a moment.* It is opened hidden now (NSWorkspace's
  `OpenConfiguration.hides`), its first window moved and sized while hidden, and only then shown and brought forward
  (`DesktopBring.Hidden`). Tried on macOS 27.3 with a small app of our own (one window at 2 % opacity, nothing else
  touched): opened hidden, its window was never on the window server's on-screen list until it was shown, Accessibility
  gave the window and took its new place and size while hidden, and its first frame on screen was the new one. AppKit
  calls a window of a hidden app a dialog (AXDialog) until it shows, so while hidden a window with a minimize button
  counts as standard. An app that makes no window while hidden is shown after 3 s and asked for one as a Dock click
  would; one with only a panel or a splash after 1 s; none stays hidden past 10 s, the lock or Quit. Not covered, as before:
  an app that comes forward by itself as it launches, one running without a window, one whose first window is a splash or
  a panel (its next window shows where macOS puts it until the next look, 0.1 s).
- *Two footnotes untrue while Bring Windows to the Desktop is on*: Virtual Display's and Larger Picture's say so now. New
  words, Noah's to read.
- `desktop-pick` 152 passed; mutants K9 to K13 and H1 to H12 are this change's.
