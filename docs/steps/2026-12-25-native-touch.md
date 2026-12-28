**Native touch, built behind a hidden switch and unproven: a device's fingers reach the Mac as fingers (2026-12-25, branch `native-touch` from main at 6621ca7).**
Noah, 2026-12-25: "Native touch should be the default. Once we test the lock screen, of course. … It is alright to build on
that label with an automatic fallback to direct touch." The Mac makes a touchscreen for the display a device is shown, and
the device's fingers become its touches. Nothing of it happens unless the default `SillNativeTouch` is set in Sill for Mac's
defaults, which nothing sets. Whether macOS gives real touches at all is what Noah's trials answer (Tests/touchprobe, draft
pull request #565; no agent makes a touchscreen on his Mac).

## What it adds

- **The wire:** kind 57, `touches` (NativeTouch.swift, JSON): `on`, this device's Touch Mode is Native Touch, and
  `touches`, every finger on the picture, whole each time. `WindowList.nativeTouch`: 0 not now, 1 it can, 2 the touchscreen
  is there. Left out by every Mac without it turned on (docs/COMPATIBILITY.md).
- **The Mac:** `NativeTouchPolicy` and `NativeTouchState` (pure), `TouchscreenReports` (pure), `VirtualTouchscreen`,
  `NativeTouchHub`; Settings › Permissions › Native Touch, only while the hidden switch is on.
- **The device:** Touch Mode's third choice, Native Touch, the first segment, only with a Mac that says it has it;
  `NativeTouchStroke` (pure). Hold, Then Drag and Follow the Pointer are dimmed in it, each saying why.
- **Checks:** `native-touch` (new, 75 mutants); `permission-rows`, `pointer-presence`, `lock-policy`, `protocol` and
  `pointer-control` extended. The gate: `Scripts/touch-check/live.py`.

## The fallback

Whenever there can be no touchscreen the list says 0 and the device's next stroke is Direct Touch, by itself. The log says
why: macOS before 27.3, no approval in this version, no Accessibility, another user on the Mac's screen, its screen
darkened, a window on no display, a display that is turned, or macOS not taking the touchscreen within 3 s (no event service; the first build also waited for the display to say
it takes touches, which it never does: his first try in Sill, 2026-12-25, was turned away by that), after which that display is not tried again until Sill opens again.

## Decisions

- **Whatever changes under a finger takes the touch back** (a cancel, then its lift), never lifts it: a lift would be a tap on
  whatever is there now. That finger then counts for nothing until it has left the glass.
- **It stays at the lock screen** (Noah, 2026-12-25, after his lock screen trial: "I want to be able to use the touch
  functionality on the lock screen. Don't remove it."). A paired device's fingers land on the lock screen as its clicks and
  keys do; a lock and an unlock take back what is down. Off console (another user, the login window) there is none.
  The first build removed it at the lock; that rule is gone from NativeTouchPolicy, LockPolicy's list and the coordinator.
- **One device's fingers at a time**, since macOS would take two devices' fingers for one hand's gesture.
- **Paired devices alone.** A touchscreen reaches further than a posted click.
- **Not while Darken this Mac's screen is up:** it lights the screen at the first input that is not a device's, and a
  touchscreen's touches cannot say whose they are.
- **No pressure from a finger.** macOS's touches have none (NSTouch, macOS 27 SDK), and Apple's driver reads a finger's
  pressure as a button held. The Pencil keeps its own path, with its pressure.
- **A first touch on a window that is covered or away only brings it forward**, since a touch lands on whatever is in front.
- **The same device as the controllers'** (IOHIDUserDevice), and the test app was moved to it, so its trials hold for Sill.

- **(Changed again the same night: the pointer goes to the last lift by a WARP, at once, no input event posted; the
  posted move took the click away even 0.3 s after the lift. Unproven until Noah tries it.)**
- **The pointer follows the finger, 0.3 s after its last lift** (the first build also moved it at the landing and at
  the lift itself, and an app that is not made for touches, which gets its click from macOS, could no longer be clicked:
  Noah, the same evening, in the Claude app), as a plain move with no button (the same day,
  after his try in a card game on the Virtual Desktop: with the pointer left on the screen beside it, the game's aim went
  to that side once the touch was over). So the pointer rests where the last touch was, as with Direct Touch; between the
  two it does not move. Not checked by a pure check or the gate: the coordinator's own code.
  A finger's message therefore makes its device the one moving the pointer, on both sides (StreamServer hands it over as
  for kind 8; the device notes it as a pointer input it sent), so the Mac's arrow is never drawn under the finger: Noah's
  question the same evening, "Will this mean the pointer always overlays the screen when you lift up your finger?" The
  count that kind 26's `seen` carries is still kind 8's and 45's alone.

## Once Noah's trials pass

(1 and 2 changed on 2026-12-26: the switch is in Settings, on, and Direct Touch is the start everywhere:
docs/steps/2026-12-26-native-touch-next.md.)

1. DONE 2026-12-25: the default (his word) is Native Touch where a Mac has it (`TouchMode.defaultWhereOffered`), with the
   check's line and its mutant turned round.
2. The hidden switch: `NativeTouchPolicy.key` gives way to a switch in Settings › Streaming (its words and default are his).
3. If "touches land OFF" on the Virtual Desktop by the ratio of its size to its backing:
   `NativeTouchPolicy.spansBacking` to true.
4. DONE 2026-12-25: touches reach the lock screen, and he keeps them there (above).

## Noah's trials, 2026-12-25 (his Mac, macOS 27.3.1; reports in the test app's folder, .build/touchprobe/reports)

- **Real touches**, on the main display and on Sill's Virtual Desktop: a tap, a drag, a two-finger pinch, five taps (5 of 5
  on the aim, 0 pt off) and a touch taken back (no tap). The pointer did not move. Made in 0.02 s, gone cleanly.
- **Making a touchscreen needs the permission to post events** (on 27.3: Privacy & Security › System & App Protection
  Override, Override System Protections). Without it IOHIDUserDeviceCreateWithProperties returns nothing, as in his first
  run. Sill for Mac has it already; controllers never needed it. Whether Choose Apps is enough: not tried.
- **Locked:** macOS marks each contact locked and gives it to the lock screen's own process; no app gets one (0 touch
  updates in the test app's window, 11 a tap unlocked). He saw the text cursor leave the password field as the taps began,
  and about 25 s after the lock his Apple Watch unlocked the Mac; whether the taps asked the watch is not known.

## Verified, and not

Verified on 2026-12-25 (macOS 27.3.1, Xcode 27.1): the host, Sill for Mac and the iOS app typecheck; `native-touch` 210 cases;
the 38 other checks that read a changed file; `permission-rows`' mutants 42 of 42, `native-touch`'s 4 of 4 run (Touch Mode's);
the descriptor compared with the test app's, 797 bytes, identical. Queued when this was written: the host's release build, the
loopback gate, the other 71 mutants, `pointer-presence`'s mutants, the photos (Scripts/harness-photos/native-touch-*.cases).

Not verified: everything about real touches; a real device's fingers; how long macOS takes to take the touchscreen; whether a
display that already takes touches (a Sidecar iPad connected) hides a refusal; the photos of Touch Mode's three segments on a
narrow iPhone.
