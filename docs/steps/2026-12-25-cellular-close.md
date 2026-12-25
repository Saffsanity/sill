**Sill for iPhone and iPad remembers how it last closed by itself, and Copy Details for Support says it (issue #526) (2026-12-25, branch `cellular-close` from main at 6621ca7).**

Why: "Sill for iPhone closes when used on cellular" (a report from before 0.7.0, with nothing more). No crash report exists: none
in TestFlight's feedback, none from the person.

What was read for a cause, in 0.6.1, 0.7.0 and main:
- The dial from away (RemoteConnector, RemoteDialPolicy, `dialSaved`): no force unwrap, no index without its count, every port
  clamped, a missing path read as unknown, a name or an IPv6 address parsed or passed by. `localIPv4Networks` takes a mask of
  no length as no shared network.
- The reader (MessageReader): lengths capped before anything is read; a piece at a time.
- The numbers of a slow link (LinkStats, LatencyMath, FramePace, FrameCushion, AudioPlayout): every division has its guard and
  every sample its clamp before `Int()`.
- The main thread: no network call, no semaphore and no lock of the network queue on it while a session connects.
- Memory: what waits is bounded (the sound's cover, the microphone's and camera's unsent bytes); frames go to iOS's layer as
  they come, compressed.
- The background: each background task is ended, at its expiry too.
- One thing that did end the app: a window listed twice by the Mac (`Dictionary(uniqueKeysWithValues:)` in the window strip), in
  0.6.1 and 0.7.0, on any network. Fixed in main since 816f3f5dd (WindowsByID). Nobody has seen a Mac list one twice.
- Settings used up the main thread's 1 MB stack on iOS 27.3 (af57373fc, in main): the app closed as Settings opened, on any network.
So: no cause found that needs cellular. Not ruled out: iOS itself ending Sill (memory, the main thread stuck inside a framework),
and a session that is lost, which goes back to the connect screen and can be told as "the app closes".

What it does now:
- `LastClose`: each run keeps a few words about itself in UserDefaults, written only when one changes: on the screen or not, the
  network (Wi-Fi, cellular, Ethernet, a VPN over them, Low Data Mode), a dial, the session (its way in, whether its picture came,
  the first reason of its end), iOS's memory warnings with what was left. A run gone while on the screen, that the person did not
  close, is kept until another one is.
- iOS's own crash report (MetricKit, after the next launch) is cut to one line and put with it: the exception, the signal, iOS's
  reason (the watchdog's too), up to 24 calls as binary and offset, which that build's symbols name. And iOS's daily count of
  ends for memory, for being stuck and for a crash. The Simulator gives neither.
- A long press on the version (at the bottom of the connect screen and of Settings) has "Copy Details for Support" beside Copy.
- The next session with a paired Mac puts one line in that Mac's Sill.log, once (ClientStats.note, which every Mac since #472
  prints): so a log sent for support has it even when nobody asked.
Nothing leaves the device otherwise. No Mac's name, address, window or person is in any of it.

Verified 2026-12-25: `Tests/checks/last-close`, 77 checks; its 51 mutants, each pattern found once (their run's result is in the
pull request). The app builds for the simulator (Debug). On the agents' iPhone simulator (iOS 27.3), one launch ended by a kill
while on the screen: the next launch said it closed by itself, with the time, the version and the system, and so did the one
after. A first launch said there is none.

Not verified: iOS's own report (the Simulator gives none); the menu's item by a finger, and VoiceOver's action; the line in a
Mac's log from a real pair. The person's app: whether it quits at all.
