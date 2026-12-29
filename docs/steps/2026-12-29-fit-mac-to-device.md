**The Virtual Desktop on this Mac's screens too: one desktop, at the device's shape (2026-12-29, branch `fit-mac-to-device` from main at 4bb0e6e, pull request #827, issue #826).**
Issue #212 asked for two ways to fill an iPad with the Mac's Desktop. The Virtual Desktop is the first: a desktop of its own, empty until
windows are brought to it. This is the second, for a person who wants the screen they are looking at, on both, without black bars on the device.

- **The switch:** Sill for Mac's Settings › Displays, Show it on this Mac's screens too, under Add a desktop for your devices. Off by
  default, the Mac's alone (`HostConfig.virtualDesktopMirrored`, the key `virtualDesktopMirrored`, the CLI's `--virtual-desktop-mirrored`).
  Nothing on the wire and nothing in the iPhone and iPad app: a device on 0.7.0 gets it.
- **How:** `ScreenMirror` (pure) says when; the coordinator's `followMirror` has each of the Mac's screens mirror Sill's display with public
  CoreGraphics (`CGConfigureDisplayMirrorOfDisplay`, `.forAppOnly`: macOS undoes it when Sill exits, a crash too). macOS fits the picture
  into a screen of another shape, so the bars are on the Mac.
- **One desktop:** a mirroring screen is no stop of its own (`DesktopDisplays.candidates`), and every Desktop asked for is the Virtual Desktop.
- **The main place:** Sill's display is the main one while mirrored, on purpose, so `Seen.isMain` does not count it and nothing is handed back.
- **Its end** (`endMirror`): before the Desktop and the windows leave the display, each screen's mirroring, mode and place as they were
  before the make. Also when macOS takes the display, and at Quit.
- **Locked or asleep** macOS refuses the change (error 1014, seen on a MacBook Pro M5 Pro, macOS 27.3.1): it waits for the unlock. A refusal
  while awake is not asked again for that display; a mirroring that goes is asked for five times at most.
- **Darken this Mac's screen** wins: a mirroring screen has nothing of its own to cover. The switch is dimmed and says so.

Defaults to confirm (Noah): the switch's name and place; that it follows Keep it after your device disconnects, so the Mac keeps the device's
shape for those 5 or 30 seconds; that a device has no switch for it.

Verified: `swift build -c release`; the pure checks, with new cases in virtual-desktop, desktop-displays, away-quality, cli-arguments and
sill-displays; the new mutants caught; the pane rendered with `-SillRenderPreviews`. `swipe-typing` fails here on main too (2 of 12145).
The display calls by themselves on a MacBook Pro (M5 Pro, macOS 27.3.1; a small program with `VirtualDisplay`, `ScreenMirror.origins` and
the same CoreGraphics calls, a 1376×1032 @2× display at 120 Hz): mirrored in 355 ms, all 4 windows on it, then the screen's own mode and
place back and the main one again. 2 of the 4 windows did not come back to their exact place or size: nothing records them before mirroring.
Not verified: Sill itself with a device. What to look for: windows after it ends, a turn of the device while mirrored, a monitor plugged in
meanwhile, a change of Color. The translations are drafts (`needs_review`).
