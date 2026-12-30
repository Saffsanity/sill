**A pairing from away tries the code's next address when one connects and never answers (2026-12-30, branch `pairing-tries-next` from main at 68619031).**
A finding of the night's reading of the app (bug-ios-client-2, 5).

**What happened.** The card said "Pairing with…" until Cancel. A pairing dials a code's addresses one after another, and one of them
took the connection and said nothing: a VPN app that completes connections itself, a port forward to a machine that is silent.
The addresses after it were never tried.

**The cause.** `RemoteConnector` limits a session's dial as a whole (20 s) and starts its addresses a second apart; a pairing had
neither (`if !sequential`). Its only limit was TCP's `connectionTimeout`, which is over as soon as TCP connects; the handshake above it
has none, and the reply's 15 s start after it. docs/remote-access-plan.md promised "each with the 10 s timeout", and pairing at home
has it (`HomeDialer`).

**What changed.** Each address of a pairing has 12 s to be ready (`RemoteDialPolicy.pairingAttempt`: TCP's ten and two more, HomeDialer's
own figure), then it ends as an address that did not answer and the next one starts. The last one's end is the card's "nothing
answered", whose words exist. A session's dial is as it was.

**Decision.** 12 s and not less: a slow phone link's handshake must fit, and nobody loses anything but time where an address is silent.
Never two at once, as before: a pairing's code allows few tries.

**Verified.** The new check `pairing-dial` dials listeners on 127.0.0.1 with real TLS: numbers in the pull request.

**Not verified.** On a device with such a VPN app.
