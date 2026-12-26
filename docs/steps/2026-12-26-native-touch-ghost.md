**Two trial mends for the window drag macOS begins after a tap at a window's top, behind hidden choices that change nothing unless set, and a line in the log that may let a later build see such a drag (2026-12-26, branch `native-touch-ghost`, stacked on `native-touch-stops` at b8f84ce7a, pull request #721).**

What stops Native Touch is in docs/steps/2026-12-26-native-touch-stops.md: a tap 5 to 45 points below a window's top can make
macOS begin a window drag 7 to 20 ms after the finger has lifted, and every touch is then taken away until a mouse button is
pressed outside that app's windows.

## The choices, read at every landing

| key (me.saffer.sill.mac) | values, the default first | what it does |
|---|---|---|
| `SillNativeTouchTitleBar` | `touch`, `click` | a finger that lands alone at a window's top goes as a touch, or as the mouse |
| `SillNativeTouchTitleBarPoints` | 52 (1 to 200) | how deep that top is |
| `SillNativeTouchGhostCure` | `off`, `click`, `activate` | what follows a tap there that went as a touch |

`SillNativeTouchPointer` is as it was. Anything else written there is the default. The log says the three as they change.

- **The window** is the frontmost ordinary one under the finger, from the window list, as for the check that another app covers
  the streamed one. With the defaults it is looked up after the touch is on its way, so no touch waits for it. At the lock
  screen, and for a finger that was down as the lock changed, there is no such top.
- **`click`** (`TitleBarStroke`): the finger is Direct Touch's, through the same `deliver`: a tap is the pointer's move, a press and a
  release at the lift; held 0.45 s and lifted in place it is a right click. One difference, chosen: a finger that moves drags
  at once from where it landed, where Direct Touch would scroll unless held first. A touch moves a title bar at once, and it has nothing to scroll.
  A second finger before anything is pressed makes both touches; under a drag it lets the button go and both count for nothing until
  they have left. Where the app has to come forward first, the click waits for it as Direct Touch's does (a touch is lost there).
  Another picture, a lock, the device gone, the switch off: the button goes up.
- **The cure `click`**: 60 ms after the lift, once no finger is down, one click just right of the menus of the app in front (`EmptyMenuBar`). It is sure
  only where a menu bar is on that display, every menu's place was read and lies in it, it is clear of the camera, no menu is
  open, and macOS itself, asked what is at the place and 16 points each side, says the bar and not an item. Else no click, and
  the log says why. The bar's right end is never used: since macOS 27 the window list does not have its items (looked at on this Mac).
  The pointer is put back 50 ms later. Never while locked, nor where a mouse button was held as the finger landed.
- **The cure `activate`**: Finder (another app with a Dock icon where the tap was in Finder) is made active by setting Accessibility's
  "frontmost", the way Sill brings an app forward already, and 50 ms later the app that was tapped again. Nothing is posted.
- **To see a ghost**: 60 ms after each lift of a finger that landed alone at a window's top, one line: the mouse buttons down by the session's state, the HID state and
  AppKit, and whether that window moved since the lift. Compare it with `Scripts/touch-check/macos.py`: if one of them says "left" for the
  ghosts alone, a later build can act only then. If the HID state does say it, the cure takes the next tap for a held mouse and says so.

## Verified, and not

`native-touch` 360 cases (48 new); all 137 mutants' patterns match (32 new); the three host files typecheck; fourteen checks that read the coordinator's
source or share its rules pass. The menu bar's rule was tried by reading alone on this Mac: Accessibility names the bar itself right of the menus, an item on each item.

Not run, for a quiet Mac (a device was connected): the release build, the loopback gate (nine verdicts more), the 137 mutants, run-all.
Not verified, Noah's to see: whether either mend works. `activate` was never tried by anybody, and that a posted click ends a ghost rests on
seven clicks that did, three of them in the menu bar.

## Known, of the trial

- The cure `click` runs after every tap at a window's top, ghost or not, and a menu or a popover that tap opened may close.
- The cure `activate` may leave Finder's windows in front of other apps' (never of the tapped one's), and the menu bar blinks.
- With `click`, a list or a page that begins less than 52 points below a window's top does not scroll with a finger that lands there: it drags.
