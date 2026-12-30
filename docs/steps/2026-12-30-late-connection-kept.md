**A connection at home that gets through at the last moment is kept (2026-12-30, branch `late-connection-kept` from main at 68619031).**
A finding of the night's reading of the app (bug-ios-client-2-verify-2, the second half of bug-ios-client-1, 3).

**What happened.** A dial that has to wait for a network (the Wi-Fi just coming back, the Local Network question just answered) gets five
seconds. One that got through within them, but whose Mac had not sent its window list yet, was cut off when they were over: the
connect screen said that the Mac disconnected, or the reconnect dialed again.

**The cause.** The timer in `connect(to:)`'s `.waiting` asked only whether a session had begun (`!connected`), and over TLS that is at the
first window list, not at `.ready`. The reconnect's own five seconds, a few lines below, ask for both.

**What changed.** That timer leaves a connection that is ready alone. `awaitFirstList` ends it ten seconds after it got through if no
window list comes, and a tap's ten seconds in all stay.

**Not changed, a question for Noah.** A tap on a Mac that refuses (Sill is not open on it) still says that the Mac "disconnected" and
starts reconnecting by itself, where docs/steps/2026-09-27-stale-pairing-fix.md has "didn't answer" and no reconnect. The words are
wrong; the reconnect may be what a person wants. It was not decided here.

**Verified.** `dial-limits`, a new check of the source: one of its seven rules fails without the mend; 6 of 6 mutants.

**Not verified.** On a device: the moment is narrow, and no test here can open it.
