**The key row's keys that Sill for Mac does itself: the Mac's half and the wire (2026-12-27, branch `key-row-mac-keys` from main at 8a56543ba).**

Noah, 2026-12-27, about the customizable key row's mock-up: "I would ship all the presets, all the new keys, everything that you think is
feasible", and earlier that a new key can be "anything that the Mac can do". The row, its editor and every key that is only a key
combination are another branch's (`key-row-build`); a third joins the two. Nothing of this is on a device's screen yet.

- **The wire**: one kind, 67 (66 is #666's), one shape: a named key pressed or looked at, and its answer. The window list names the keys
  the Mac does now (`macKeys`), so the next key is one more name. docs/COMPATIBILITY.md has the rules.
- **Whose press counts**: a paired device's alone, on an unlocked Mac, ten a second, judged as it comes and again at its turn. Refused at a
  locked screen, where a key press of a paired device is taken: these act on what the lock hides.
- **Fourteen keys**: Shortcut, Sound Output, Mute Mac Mic, Switch App, Left Half, Right Half, Fill Screen, Next Display, Open (a folder or
  a web address), Stay Awake, Eject Disks, Pick Color, Sleep, Stage Manager. None asks macOS for a new permission, so Settings ›
  Permissions has no new row: the window keys and Switch App use Accessibility, which Sill has.
- **Left out**: Dark Mode (only by Apple events to System Events, a new permission; a shortcut does it without). Copy Text (the device reads
  the picture it already has), Snippet and Today's Date (typed as kind 8 text, which every Mac takes): the device's alone, nothing to ask
  the Mac for. An app to open is kind 7, as the Apps list's.
- **Shortcut**: Apple's own command, `shortcuts list --show-identifiers` and `shortcuts run <identifier>` (its man page). Only an identifier
  is ever given to it. Ended after ten minutes and as Sill quits; four at once. A device hears that it ran, or after three seconds that it
  runs. The switch is Settings › Devices, Devices Can Run Your Shortcuts, on by default: Noah has not answered that question.
- **Mute Mac Mic** mutes every microphone, not only the chosen one, for an app may record from another; one without a mute has its level put
  to 0 and given back, the level kept across a restart (`macMicLevels`). One with neither is named to the person. Sill Microphone, a
  device's own voice, is left alone. It stays muted when Sill quits.
- **Stay Awake** is a power assertion against idle sleep; the display still sleeps. The Mac's menu has a line only while it is on.
- **Windows**: the streamed window, or on the Desktop the one with the keyboard. One on Sill's own display or in full screen stays, and says so.
- **Every wait on Core Audio has an end** (`MacSound`): coreaudiod has been seen not to answer for minutes.
- **The log** has one line for every ask and never names a shortcut, a folder, an address, a disk or a color.
- **Test hosts** do none of it: `RecordedMacKeys` says what it was asked.

What was verified and what only Noah's Mac can show: the pull request's description.
