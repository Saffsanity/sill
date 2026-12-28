**Sill's Live Activities, a switch and a tick for each (2026-12-26, branch `live-activities`, stacked on `widgets-build`).**

Noah, 2026-12-26: "I would like it to be a switch in settings and there to be a checkbox menu or something along those lines
that allows users to decide which live activities they want to use instead of having them all, but by default enable them all."

What: files on their way (iOS 26's own card), the microphone and the way back (Sill's card), in that order, each a commit.
docs/live-activities-plan.md has the rules, what each costs, what Apple says and what was not built (the Mac's sound, a
recording, "tell me when it's done").

Decisions:
- The rows are on Connection and Security, under Stay Connected in the Background, the other row about leaving Sill.
- Off is off: a kind unticked is not a hidden card but the thing itself ending as before.
- `appInForeground` stays what it was (the picture stops 3 s after Sill is left, whatever goes on): what keeps the session is
  `liveKeeps`, beside it, read where iOS's 30 seconds are asked for and where they end.
- The microphone's card gates the microphone, not the other way round: LiveActivities.Board is the one place that knows, and it
  is checked over random turns.
- One attributes type and one card for both of Sill's kinds, so the microphone's can turn into the way back with Sill away,
  when iOS starts none.
- With the tick, the microphone also goes on under Control Center and a half covered Sill, where it used to pause.
- The files' card names the file since Noah's answer to the mockup, which came after the build ("File names can show on the lock
  screen. That's totally fine."); before, it had a count. 24 characters of a name: iOS cuts a title at its end, where the Mac is.

For a branch that adds a kind: a case in `LiveActivities.Kind`, its rule in `Board`, its face in `LiveFace`, its words.

Added 2026-12-26 08:05: GitHub's run of every pure check failed on one line of `mac-kind` ("no other file names a Mac's picture
itself"): the DEBUG gallery's made-up Macs gave their kinds as bare words. They are `(name:, kind:)` now, which the rule reads as kinds.
Nothing a person sees changed; the cards always drew the Mac through `MacIcon`.

Reviewed by another agent on 2026-12-26 (review-setup), two faults mended: the way back's card started only because the microphone's hub
happened to look at the right moment (Sill still reads as in front while iOS says it is about to be left); and iOS's own end of its task for
files stopped a transfer the person was looking at.

2026-12-26, with `widgets-build` merged in again: its check wants every action to say what it asks before it runs. Stop Microphone, the only
action Live Activities adds (Stop on the files' card is iOS's own), says `.alwaysAllowed` and is the one exception, named in `quick-widget`'s
rules: Noah's rule is "No card means no microphone", and stopping must have nothing of Sill's in its way. In exchange `live-activities` holds it
to turning Share Microphone off and nothing else. Apple's documentation says a card's buttons wait for the unlock on a locked device;
the swipe is the way without one (docs/live-activities-plan.md).
