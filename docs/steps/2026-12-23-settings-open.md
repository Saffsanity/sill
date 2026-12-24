**Settings comes up whole: its ground with its rows, not after them (2026-12-23, branch `settings-open` from `test-build-071-fixes` at f0c379db, into `test-build-071`).**

Noah, on his iPhone Duo with the fixes test build: "The background loads in too slowly when accessing Settings."

What was seen (stills of the cover upright, the opening slowed twenty times: settings-look's own `cover-opening-1` and `-2`, taken
2026-12-22 at 095e3db3, whose code for this is the test build's): at the first frame the Mac's name, Done, every card and every
line of words stand in their places over the stream, its buttons and its keys showing through; the pane's dark ground is a sheet
whose top edge climbs from the bottom of the screen and reaches the top 0.35 s later. The controls (Quality, Resolution, Frame
Rate) start tiny and grow, and the cards slide 16 pt sideways into place. The pages of the menus do the same from the side, and
going back the page's words vanish at once and an empty ground slides off (settings-look's `cover-push-*`, `cover-back-*`).

Why: since #604 nothing inside Settings' screens is animated (`still`, SettingsPager.swift), so that UIKit's controls do not grow
into place. The pane came with `.move(edge: .bottom)`, which is laid out, and SwiftUI hands a laid-out move down to each view that
draws something, which goes there with its own animation: the rows, having none, at once; the ground, outside `still`, in 0.35 s.

What it does:
- `MovedWhole` (iOSClient/SettingsPager.swift): a geometry effect used with `ignoredByLayout()`. The pane, a page and the first
  screen under it are drawn aside and come to their place as one picture, laid out from the first frame where they come to rest,
  the ground under the status bar and beside the cover's camera too. The layout does not see the move, so nothing in the pane is
  laid out again at each frame. Reduce Motion's fade, the times (0.35 s up, 0.25 s down), VoiceOver and the keyboard are as they were.
- `SettingsPane.travel`: how far it comes, its height and the ground over it under the status bar.
- Checks: settings-look (four more, seven mutants, G1 to G7; it now reads StreamScreen.swift too) and settings-pane (one more, M32).
- `Scripts/harness-photos/settings-open-duo.cases`: each opening, closing and page as five stills of one launch.

Verified without a simulator: settings-look (732), settings-pane (489), settings-menus (410); the 23 mutants of the pager and of
the move all caught; the new modifier typechecks alone. The build and the photos: see the handoff's next/settings-open/PROGRESS.md
until they are written here.

Second part, the same day. Noah, with the above on his Duo: "The settings menu looks low frame rate when it appears and is in use
to me on duo outer screen and inner screen. It should run at 120Hz for 120Hz displays."

Cause: SwiftUI's animations ask the screen for nothing, and an iPhone then gives 60; read in the iOS 27.1 simulator's SwiftUICore
(disassembled: `ViewGraphDisplayLink.setFrameInterval` gives the link `CAFrameRateRangeDefault` for interval 0, 80 to 120 only for
an interval of 1/80 or less, and the interval comes from the transaction's `animationFrameInterval`, which is Apple's own and nil).
While Settings is used, every second's figures and every window's picture also drew the whole stream screen and the pane anew.
`MovedWhole` leaves nothing flattened.

- `SettingsPace` (new, iOSClient/SettingsPace.swift) and `SettingsRate` (SettingsPlace.swift): the screen asked for its fastest
  while Settings moves or is used, SwiftUI told to draw at each refresh of a move, nothing at rest.
- `StreamClient.underSettings`: what only the covered screen shows is not published.
- DEBUG `SettingsFrames`: the frames a second of each move and scroll, on the console, and at the pane's foot on a device while
  Stats for Nerds is on. `Scripts/harness-photos/settings-frames-duo.cases` compares before and now on the simulator.
- Checks: settings-look 748, its new mutants H1 to H21 caught, and C10, an older one no case caught, by a case of its own.

Only a device says the rate: a simulator's screen is 60 Hz. Measured there (queued): Sill's work for a frame, the time from the
tap to the first, and whether SwiftUI draws at each of 120 beats a second.

GitHub's run failed on two checks that came with the base, `mac-ethernet` (it did not compile without FrameCushion.swift) and
`recording` (the keyboard's development record named Documents itself). Both were already fixed in 7619cda23, cherry-picked here.

Third part, 2026-12-24. Noah, with both parts and every animation's rate (docs/full-rate-plan.md) on his Duo: "The only things that
really don't [feel like 120] are opening and closing settings and opening and closing menus within settings", and "touch takes a second
to start working when switching panels … Only when switching to the main settings". The count there: 57 to 59 places a second beside a
screen at 104 to 113 Hz, 64 frames for a "0.35 s" move, 55 to 98 ms before the first.

- Why 58: SwiftUI's animations go on only at its own display link's ticks, and it asks that link for 120 only for a view moving fast in
  the layout, never for a geometry effect (disassembled; docs/full-rate-plan.md, "Why 58"). `FastClock` in the beat's place.
- The touches: `AnyTransition.lettingGo`, on a menu's page and on everything else in the app that can be touched and leaves.
- The tail: `Settling`, the same spring over at 0.45 s.
- `MoveCount` says main's work whichever turn of the run loop did it, refreshes with nothing new, SwiftUI's steps, what it asks. New
  harness step `touch`; one argument for each suspect (docs/BUILD-AND-RUN.md, `-SillFullRateClock`).
- Checks: full-rate 36 rules and 49 cases (10 new text mutants, 5 compiled), settings-look (E18 to E20), settings-pane.

Learned: a view that leaves by an effect with `ignoredByLayout()` is touched where it stood, all of its transition long.

Verified without a device or a simulator: both configurations typecheck; the three checks; the 39 text mutants of full-rate. The
builds, the other mutants, the touches on the simulator and the photos at rest: queued, see the handoff's
next/settings-open/PROGRESS.md. The rate itself: only Noah's Duo says.

Fourth part, 2026-12-24. The third on Noah's Duo (Debug, hdr-on-fixes-4 with c5f9490b4): Settings' first openings, every close but one
and every page at 99 to 119 a second; every opening after the first visit to a menu's page at 56 to 60 (7 of 7). One close, right after
a long scroll, 67.

- Cause, by the console: those openings, and only those, scrolled the rows back to their place as the pane appeared
  (docs/full-rate-plan.md, "Why every opening after a menu's page was slow"). How that slows SwiftUI on iOS is not known; on a Mac bench
  it does not.
- `SettingsStarts` (SettingsPlace.swift): opened as it was closed, each scroll view is made where its rows stood. `ClockWatch`
  (FullRatePolicy.swift): SwiftUI's clock started again where it falls to half the rate. `Moves.begun`: it starts with the move.
- 520 to 570 ms was the move's 458 to 470 and the wait before its first frame; 0.45 s stays.
- The wait: rows known to scroll are no longer made twice at each opening. `Moves.step` (DEBUG) names what is left, tap to first frame.
- `MoveCount` says when SwiftUI is at half the screen's rate, and which of three it is.
- Checks: settings-look 755, 13 new mutants (C12 to C21, E21 to E23) caught; full-rate 57 cases and 38 rules, its 43 text mutants caught.
  The app typechecks as Debug and Release. Its builds, photos, all mutants and run-all: the handoff's next/settings-open/PROGRESS.md
  until they are written here.
