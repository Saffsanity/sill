**Native Touch says Experimental wherever a person meets it, and both switches say what to do when touches stop working (2026-12-27, branch `touch-experimental`, stacked on `native-touch-next` at 5ad9390d3, pull request #720; this one is #751).**
Noah, 2026-12-27: "0.8 should ship with native touch marked as experimental."

## What it does

- **The badge** is the first-time setup's (pull request #724): "Experimental", amber in a thin amber capsule, the same size and colours
  (`ExperimentalBadge`), growing with the text to twice its size.
  - Device, Touch Mode's row: after the title, by the mode chosen ("The badge follows the mode", below). At first it stood under the
    three choices, whatever was chosen.
  - Mac: after the name on Settings › Streaming's switch and on Settings › Permissions' row (`NativeTouchName`), in that window's
    smaller type, light and dark.
  - VoiceOver: "Native Touch, Experimental" on the Mac, "Touch Mode, Experimental" on the device.
- **The way out**, one sentence under each switch (`whenTouchesStop`, TouchMode and NativeTouchPermission). macOS can begin a window
  drag by itself after a tap at a window's top and then takes every touch away until a mouse button goes down outside that app
  (docs/steps/2026-12-26-native-touch-stops.md: seven of seven in macOS's log, three of them in the menu bar). In Trackpad mode a tap is
  that mouse button.
  - Shown in every mode, not only in Native Touch: it would go at its own first step.
  - The device's says "(tap Desktop to see it)": a finger's place is a fraction of the picture (`InputInjector.point`), so while a
    single window streams no tap can reach the menu bar.
  - On the Mac it is left out where macOS is too old for Native Touch.
- README and docs/DEVELOPMENT.md say it too. The Mac's menu does not name Native Touch, and Settings' first screen says Touch Mode
  alone, so neither has a badge.

## The badge follows the mode (Noah, later on 2026-12-27)

Noah, with a screenshot of Settings where Direct Touch is chosen: "This shows Native Touch when a different mode is enabled. Instead of
the second line, just add the experimental badge next to Touch Mode. Likewise, when Direct is selected have a green badge similar to the
experimental badge that says Recommended." He saw a mock-up of the three states and said "Build it".

- The line under the choices is gone. One badge after the title "Touch Mode": Direct Touch Recommended, green, in Experimental's shape
  and size; Native Touch Experimental, as it was; Trackpad none. It shows with every Mac, also one without Native Touch.
- It keeps the room of the widest badge (`TouchModeBadge`), so the row never changes between one line and two as a mode is picked, and
  the choices stay under the finger. Title, badge and choices need about 530 points in the card at the ordinary text size; with less
  the choices go under the title, as `AdaptiveRow` did before when they did not fit.
- The line said and opened nothing but the name and the badge. What Native Touch does and the way out are the two footnotes under the
  card, and they stay, in every mode; so the badge needs no tap.
- VoiceOver: the title is heard with its badge ("Touch Mode, Recommended"), then the choices. Without a badge it is hidden as in every
  such row, whose choices carry the title.
- Left alone: Sill for Mac's two rows, where the badge is of Native Touch itself; the setup and the tour (#724), whose cards are of one
  mode each. The setup's own Recommended is a filled blue capsule.
- "Recommended" is the setup's word too, so its drafts in the eight languages are written (#724's words).

## With the other drafts

- **#724** (the setup) has the tour's card "The Picture Is a Touchscreen", which is not on this branch. Its badge is a patch for the
  branch that lands second (the pull request says where).
- **The favorites and the search**: that branch moves Touch Mode's control into a property of its own; the badge's row goes with it, and the
  search is given the badge's word and the new sentence. A patch, too.
- **The languages**: "Experimental" and "Native Touch" have drafts already (#724's words); the two new sentences have none.

## Verified, and not

`pointer-presence` 470 cases, `permission-rows` 82, `settings-menus` 440, `settings-look`, `tour` and repo-rules pass; the changed files
type-check, the app's in Debug and Release. Drawn off screen with macOS's SwiftUI from the files' own code: the device's card 264 to
560 points wide at five text sizes up to the largest (the closed Duo's column is 350 upright): the badge is whole in all 25; the
Mac's section and row in each state, light and dark.

The badge that follows the mode: both changed files type-check in Debug and Release; repo-rules holds; every mutant pattern of the two
checks still finds its line (by text alone). Drawn off screen the same way, each choice, with and without Native Touch, at five widths (264
to 640 points) and five text sizes, and right to left at the ordinary size: the card's height is the same for all three choices in all 25, one
line at 640 points and two at 560 and less at the ordinary size. At 264 points the three choices are wider than the card (before this too;
no layout here is known to be that narrow).

Queued for a quiet Mac: the checks `pointer-presence` and `settings-menus` after this change, the mutants (nineteen new, nine of them for this badge), the Mac's
release build, photos of each choice on the Duo (closed, open), an iPhone and an iPad mini. The first badge's photos were taken (Duo, iPhone). Not tried on a real
Mac by this branch: the way out itself, which rests on macOS's log.
