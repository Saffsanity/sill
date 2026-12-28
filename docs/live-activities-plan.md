# Sill's Live Activities

Noah, 2026-12-26, on the mockup: "I really like your concept for the live activities. It looks really good. I would like it to
be a switch in settings and there to be a checkbox menu or something along those lines that allows users to decide which live
activities they want to use instead of having them all, but by default enable them all. Enable live activities by default."

## What there is

Settings › Connection and Security › Live Activities, under Stay Connected in the Background: one switch, on by default, and
under it a tick for each kind, all ticked by default. A kind is what lets something go on once Sill has left the screen, and the
card that says so. Unticked, or with the switch off, nothing of it runs and that thing ends as it did before.

| Kind | Goes on | Its card | Ends | Costs |
| --- | --- | --- | --- | --- |
| Files on Their Way (iOS 26) | a transfer the person began, to its end | iOS's own: "Sending Budget.xlsx to ‹Mac›" or "Sending Budget.xlsx and 2 more to ‹Mac›", "42% · 1.2 GB of 2.9 GB", stop | with the transfer; stopped on the card, the transfer stops | what the transfer costs anyway; the session's pings meanwhile |
| Your Microphone | the microphone, and the Mac's sound with it, while an app on the Mac listens and Share Microphone is on | Sill's: "‹Mac› hears you", a clock, Stop Microphone | with the microphone; swiped away, Share Microphone goes off; eight hours | the microphone, its encoder and about 7 KB/s, the Mac's sound and at most about 25 KB/s; no picture |
| The Way Back | nothing more than before: the session, for iOS's 30 seconds | Sill's: "Connected to ‹Mac›", the time left; then "Your session has ended" for 15 minutes | as the person is back | one start and one end of a card each time Sill is left; nothing runs for it |

Rules (LiveActivityPolicy.swift, `Tests/checks/live-activities`):
- Sill shows one card of its own at a time. The microphone's comes first; ended with Sill away, it turns into the way back.
  iOS's card for files stands by itself, and there is no way back beside it nor beside Picture in Picture.
- iOS starts a card only while Sill is on the screen. So the microphone's starts as the microphone does, and the way back's as
  Sill is being left (UIKit's inactive: Control Center over Sill starts one too, which goes as Sill is back). Sill's state says so
  only once the notification of it has gone out, so the keeper looks again a turn later.
- No card, no microphone: away from the screen it records only while its card stands. That is one line in
  StreamClient+Microphone (`d.foreground`), and MicrophonePolicy's rules stay as they were.
- A card never goes on claiming. Sill says it again each minute; two minutes without a word and iOS itself turns it to "Not up
  to date" (`staleDate`). What an earlier run left goes at launch.
- A call on the device pauses the microphone; the card says so. iOS lets nothing run for that, so the session has iOS's 30
  seconds until the call ends, whatever Stay Connected in the Background says.
- The files' card names the file (Noah, 2026-12-26: "File names can show on the lock screen. That's totally fine."): "Sending
  Budget.xlsx to ‹Mac›", "Receiving Budget.xlsx from ‹Mac›"; several, the first name and how many more; both ways at once,
  "Budget.xlsx and 4 more on their way". A name over 24 characters is cut in its middle ("Quarterly Bu…t 2026.xlsx"). While no
  name is known (photos still coming out of the library) it counts: "Sending 3 files to ‹Mac›". Sill's own card names no file.
- A transfer's end waits on the chip until Sill is seen again. Files that came while the device was locked get their strict
  protection at the next unlock, and Save to Photos waits for it.

## What Apple says (read again on 2026-12-26, with the iOS 27.1 SDK)

- BGContinuedProcessingTask (iOS 26): only in response to someone's action, submitted in front, network allowed, must report
  progress or may be stopped; a person's stop and iOS's own look the same to the app (`expirationHandler`), so the chip says
  "Sending stopped." for both. Not with Sill in front: no card stands over it then, so it was iOS, at a transfer that stood still
  (waiting for the Mac's answer, or for photos to come out of the library). The transfer goes on, and iOS is asked again with its
  next word.
- A Live Activity: started in front, eight hours, 4 KB, updated by the app while it runs; a LiveActivityIntent runs in the app.
  `isDynamicIslandLimitedInWidth` (iOS 27): the Duo, an iPhone on its side.
- A button on it, with the device locked: "buttons and toggles are inactive" until the person unlocks (Adding interactivity to widgets
  and Live Activities). An action's own `authenticationPolicy` can ask for more, and its default lets it run on a locked device;
  whether that
  lifts the wait on a card Apple does not say (reports on its developer forum say it does not for widgets). Swiping a card away is possible at any time, and Sill hears it.
  So Stop Microphone says `.alwaysAllowed`: Sill adds no unlock of its own to stopping a microphone, and on the Lock Screen the swipe
  is the way without one. Every other action of Sill's asks for the unlock (`quick-widget`).
- An app that records keeps running with the audio background mode; recording cannot begin in the background.

## Not built, and why

- The Mac's sound after leaving Sill, without the microphone (with it, it goes on since 2026-12-28: a call has two halves,
  docs/steps/2026-12-28-leave-sound.md): iOS keeps an app that plays only while there is something to hear, and its own player on
  the Lock Screen (play, pause) is the better sign for it than a card of Sill's. It changes what is heard, so it is a piece of
  work of its own.
- A recording that goes on: iOS keeps no app running for that alone. It needs the sound above first.
- "Tell me when it's done": it needs a server.

## Only a real device can show

The real cards and the island (the Duo's, closed, above all), and how much of a long title iOS shows on its card for files; whether iOS keeps a carried transfer's connection with the device
locked, whether Stop Microphone waits for the unlock and the swipe does not, and what its card shows at the end; whether the microphone comes back by itself after a call with Sill away; whether
"Your session has ended" goes as Sill comes back; what the battery says.
