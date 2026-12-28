**The key row's keys that Sill for Mac does itself: the Mac's half and the wire (2026-12-27, branch `key-row-mac-keys` from main at 8a56543ba).**

Noah, 2026-12-27, about the customizable key row's mock-up: "I would ship all the presets, all the new keys, everything that you think is
feasible", and earlier that a new key can be "anything that the Mac can do". The row, its editor and every key that is only a key
combination are another branch's (`key-row-build`); a third joins the two. Nothing of this is on a device's screen yet.

- **The wire**: one kind, 67 (66 is #666's), one shape: a named key pressed or looked at, and its answer. The window list names the keys
  the Mac does now (`macKeys`), so the next key is one more name. docs/COMPATIBILITY.md has the rules.
- **Whose press counts**: a paired device's alone, on an unlocked Mac, ten a second, judged as it comes and again at its turn. Refused at a
  locked screen, where a key press of a paired device is taken: these act on what the lock hides.
- **Fourteen keys**: Shortcut, Sound Output, Mute Mac Mic, Switch App, Left Half, Right Half, Fill Screen, Next Display, Open (a folder or
  a web address), Stay Awake, Eject Disks, Pick Color, Sleep, Stage Manager. The window keys and Switch App use Accessibility, which
  Sill has. Open makes macOS ask once whether Sill may use Documents, Desktop or Downloads (below).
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
- **No key makes Sill wait** (evening of 2026-12-27, Noah's first trial). Open for Documents stood on the main thread, in
  `NSWorkspace.selectFile(nil, inFileViewerRootedAtPath:)`, while macOS asked on the Mac's screen whether Sill may use that folder. He was
  looking at his iPhone, nobody answered, and Sill's watch opened Sill again after 60 s, twice. Now:
  - What another process, a disk, a server or a person has to answer runs on a thread of its own (`MacKeyAway`), also for Stay Awake,
    Sleep, Eject Disks, the picked color's copy, the window keys and Switch App.
  - Open runs Apple's `open` command in a process of its own, ended after 120 s, not NSWorkspace on another thread. Apple's pages call
    NSWorkspace safe there, but a developer reported its reveal call crashing off the main thread on macOS 26.4 (Apple's forums, 820622),
    and an `open` that waits holds nothing of Sill's.
  - A key not done in its time (5 s; window keys 8, Switch App 10, disks 150) is answered `waiting`: the device says to look at the Mac.
    It goes on, a second press begins nothing, and a late end is one line in the log. The picture does not jump to a folder that opened late.
  - A press is a line as it is taken ("Open, taken.") and one as it ends.
  - A window of Sill's own is moved on the main thread as before: AppKit stopped Sill for that on 2026-12-27 at 06:43 (build 4403).
- **The folders' row** (night of 2026-12-27; Noah: "Open with Documents Desktop and Downloads. Should do A.", A being: keep the three, macOS
  asks once for each, and Settings › Permissions gets a row). One row, "Documents, Desktop, and Downloads", with a line for each: they are one
  feature's and one place's in System Settings, but macOS asks about each by itself.
  - macOS has no public call for this permission's state, so the row says what Sill saw last (`MacFolders`, kept as `openKeyFolders`): Not
    opened yet, Opened last time, Didn't open last time. Not "allowed" and "refused": Apple's `open` says only whether it opened. An open that
    nobody answered within 120 s changes nothing. Removable Volumes' row beside it reads TCC's private preflight; this one doesn't.
  - Allow… and Try Again open the folder at the Mac by the key's own steps (`MacKeyHub.openHere`), for macOS to ask while the person is there,
    as Screen Recording's and Accessibility's Allow… have it ask. One folder at a time, a device's included.
  - Showing the row asks nothing; `calls.py` reads its files for that. Info.plist now says why for each folder, in macOS's own question.
- **The watch** holds a reopening while macOS asks something, but knows a question only by a call marked `mayAsk` or a loop that turns; Open's
  call was neither. Nothing changed there: with Open off the main thread the case is gone.

What was verified and what only Noah's Mac can show: the pull request's description.
