**Native Touch has its switch on the Mac, on by default, and whoever never chose a Touch Mode stays in Direct Touch; before that, the first touch after the picture's display changes is not lost, and Sill's launch no longer names another user (2026-12-26, branch `native-touch-next`, stacked on `native-touch` at 0e848e0a3, pull request #682).**
What docs/steps/2026-12-25-native-touch.md left for after Noah's trials, and two mends of what it built. Its pull request waits
for #682's merge; then main is its base.

## The switch, the row and the start (Noah, 2026-12-26)

His words, on the mockup's two questions: "For number 1, I agree with your suggestion of direct touch with native touch as a
choice. I think anyone who's been using the app should default to whatever they were already using. For new users, it should
default to default touch", and "Also on the Mac side, it should default to on for native touch."

- **Settings › Streaming › Native Touch**, between Send audio and Use iPhone and iPad controllers (`HostConfig.nativeTouch`,
  key `nativeTouch`): on in Sill for Mac, off in the CLI, which can make no touchscreen. At once, both ways: off takes the
  fingers back, removes the touchscreen, and Touch Mode on the device goes back to two choices; on, a device says again
  what it wants. Below it, where something is missing: Accessibility, Apple's approval (a build from source), or a macOS
  before 27.3, where the switch is dimmed and reads off while what is saved stays for the day macOS is updated.
- **Nothing is made until a device asks**, so on by default costs a Mac nobody uses it with one look at the display shown as
  the source or the windows change.
- **Offered only where it can ever be** (`NativeTouchPolicy.offered`: the switch, macOS 27.3, Apple's approval). With the
  switch hidden, a Mac that had it on and could not said 0, and the device showed a third choice that never worked. On by
  default that would be every Mac before 27.3, so those now leave `WindowList.nativeTouch` out, as every Mac before it. What
  passes (Accessibility, a darkened screen, a turned display) is still 0. Nothing new on the wire.
- **The hidden `SillNativeTouch` is gone**: what it said becomes the switch's at the first launch, once, and the key is
  removed (`NativeTouchSettings.toSave`). `SillNativeTouchPointer` stays hidden, as it was.
- **Settings › Permissions › Native Touch** from macOS 27.3 on, the switch on or off: the name of the list macOS keeps
  Accessibility in there, the three steps while it is not allowed, and the button that opens it.
- **Touch Mode**: a device that never chose is in Direct Touch with every Mac (`TouchMode.stored`; the first build made Native
  Touch the start where it was offered). A choice stays. Direct Touch, the default, is
  the first of the three, then Native Touch, then Trackpad (Noah, 2026-12-26: "It should be the first option at the top. I
  don't know why it's the second option."; Native Touch stood first until then). The sentences under the row stand in the
  same order, their words unchanged.

## The launch's line

Every launch logged "Native Touch: not while another user is on this Mac’s screen." with nobody else there. The lock's gate
says off console until its witnesses are first read (LockPolicy.Reader.gate: unknown counts as off console), and the
coordinator pushes to NativeTouchHub before that. Now the push also says whether the lock was read (`Mac.lockRead`,
LockGate.established), and the reason until then is its own: "not until Sill has read whether this Mac is locked, a moment
after it opens." No touchscreen is made before that, as before. The next push follows the first reading (`lockChanged`).

## The first touch after the display changes

A device is told the touchscreen is there (2) until the next list, so where the picture's display changed and nothing had
told NativeTouchHub, the landing itself was the first to notice: the new touchscreen was asked for at that moment, and the
finger, with macOS not ready for it, counted for nothing until it left. Two changes:

- **The landing waits** (`NativeTouchState.waiting`): fingers that land while the touchscreen is being made are kept, message
  by message (of moves the newest alone), and go to it in their order the moment macOS has taken it (0.02 to 0.1 s in the logs
  of Noah's Mac). At most 0.5 s: a tap much later than the finger is not wanted. Anything that takes touches back (another
  window or display, a lock, a wake, the device or its Touch Mode gone, a refusal) drops them, and what is still on the glass
  counts for nothing until it has left. One device's fingers wait, never two's.
- **The touchscreen follows a window that moves to another display** as the catalog notices (`windowsChanged`), not at the next
  landing. Never while a finger is down: it may be the finger that drags the window.

The Desktop's own steps, the Virtual Desktop made again and a turn already pushed as the source starts again.

## Verified, and not

Verified on 2026-12-26, one at a time while Noah streamed: `native-touch` 286 cases, `permission-rows` 76, `away-quality`,
`pointer-presence`, `lock-policy` and repo-rules pass; every mutant's pattern matches (96, 51 and 183; 7, 9 and 5 more than
before); the changed files of the host, Sill for Mac and the iOS app typecheck. Settings' section and the Permissions row,
drawn off screen from SettingsPanes.swift's own code, are byte for byte the mockup Noah saw, in all eight pictures of it.

With Direct Touch first (the same day, while he streamed): `native-touch` 286 cases, `pointer-presence` 467 and repo-rules
pass; every mutant's pattern matches (99 and 100, five of them new: the order of the choices and of their sentences);
PointerPresence.swift and HostSettingsPanel.swift typecheck, Debug and Release.

Queued for a quiet Mac (next/quiet-queue): job native-touch-next, the release build, the loopback gate
(Scripts/touch-check/live.py) and the four checks' mutants; job photos-touch-order, the app's build and the Touch and
Trackpad page on the Duo, closed and open, with a Mac that has native touch and with one that has not.

**Three mutants lived** in the first run of them all (the quiet queue, on native-touch-ghost, which holds this branch), each a
gap of the check, none a fault of the rules: macOS's late answer about the display before, a finger that rested past the wait
and then moved, and a lock read at last that still says another user. A case each (289 cases); the three are caught.

**Found by the review of 2026-12-26:** of fingers that wait for the touchscreen, a move took the place of the message before it also where that
was a second finger's landing (or the next tap's), so that finger landed where it had moved to. Every landing is kept now; one case, which
fails on the rule as it was, and two mutants, both caught (292 cases, 100 mutants, of which the four about waiting ran).

Not verified: the hidden switch taken over in a real Sill for Mac's defaults (its rule is checked, the reading and removing
are HostSettings' own code); the switch turned off and on with a device connected; a real touchscreen. Where a whole tap
waited, its landing and its lift reach macOS in the same moment; whether macOS then makes a click of them is Noah's to see
(before this the tap was lost either way).
