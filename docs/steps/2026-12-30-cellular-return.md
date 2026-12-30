**Back in Sill on another network, it reconnects up to ten seconds sooner (2026-12-30, branch `cellular-return` from main at 68619031).**
A finding of the night's reading of the app (bug-ios-client-2, 2).

**What happened.** Stream at home, leave Sill, go out, open it on cellular. The session had ended while Sill was away, and its reconnect
starts at the return. It could wait 13 s before it tried the Mac's address from away, though home was plainly left.

**The cause.** `remoteDialDue` holds a remote dial until ten seconds after the Mac's row went, since such a Mac mostly blinks, unless
the device is on another network than when the session ended. `endSessionInBackground` notes that network, and `resumeHeldReconnect`
wrote the return's over it. Where iOS had told Sill of cellular first, both were cellular: "the same network".

**What changed.** One line gone: the return keeps the network the session ended on. The times still count from the return.

**What it can cost.** A device back at home whose list of networks changed meanwhile (a VPN turned on) counts as moved, so where the Mac's
row happens to be gone at that moment, a remote dial goes at 3 s and not at 13. A session made so moves home by itself.

**Not mended.** A session that iOS put to sleep with Sill, rather than one Sill ended, is only seen as lost at the return, and its
network is noted then: the same wait can come there.

**Verified.** `held-reconnect`, a new check of the source: 5 rules, 5 of 5 mutants; one rule fails without the mend. `remote-rules` has the
two times: 3 s and 13 s.

**Not verified.** How often iOS tells of the network first: only a device can say.
