**What you do right after a pairing is not cut off ten seconds later (2026-12-30, branch `after-pairing-watch` from main at 68619031).**
A finding of the night's reading of the app (bug-ios-client-2, 8).

**What happened.** The session of a Mac just paired has ten seconds, and then the connect screen says "‹Mac› is saved. Tap it to connect."
A tap on another Mac within them was let go when they were over, with those words about the first one. Another pairing begun
within them lost its card while its dial went on.

**The cause.** Nothing but a session ended `afterPairingWatch`, and as it ends it lets go whatever connection is coming up and sets the
pairing idle, whosever they are. The pairing's own remote dial, failing late, set the pairing idle too.

**What changed.** `endAfterPairingWatch`: a tap on a Mac, Connect Remotely and another pairing, from away or at home, end the watch
first, and the checkmark with it. The pairing's failed dial and a goodbye go through it too, so after that they take no card away.

**Decision.** What the person began has limits of its own (a tap ten seconds, a remote dial twenty), so nothing stays for ever without
the watch.

**Verified.** `after-pairing`, a new check of the source: 10 rules, 9 of 9 mutants; without the mend 7 of the rules fail.

**Not verified.** On a device.
