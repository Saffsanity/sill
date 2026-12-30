**How far a handshake that never finished had got, said by the Mac and by the device (2026-12-30, branch `handshake-reach` from main at 68619031).** For issue #572. An
instrument, not a cure.

**The report.** An iPhone (0.7.0) that paired and connected once over Wi-Fi, and after a force quit of Sill on the iPhone never again: "didn’t answer" at every tap, Remote Access through a
VPN fine throughout, the Mac's firewall off, no content filter. The Mac's log: "connections never finished their TLS handshake (timed out)".

**What the code says a force quit leaves behind.** Nothing that a new dial would meet:
- *A ticket.* None: `RemoteTLS.options` turns tickets and resumption off at both ends, so every handshake is a whole one.
- *The key.* The device's is in its Keychain, given back before it was ever used (`DeviceIdentity`), and the same one goes to both doors; the VPN's worked. The Mac's
  key and trust list are the same for both doors too. A key refused would be a refusal in the log, not a time-out.
- *The session the Mac still holds.* It is its own connection, on no port and in no place of the door's: `DoorPolicy.Places` counts only connections not yet admitted. It ends by the reset or by
  keepalive (5 s, then 3 probes 2 s apart), and holds up no other meanwhile.
- *A blocked queue.* The 4 or 10 second deadline that wrote the line runs on the very queue a handshake needs, so that queue was running.
- *The listener.* With Direct Wireless on it is replaced 10 s after the last device left (`DirectRest`, since 0.7.1, so not in the report's build). The new one is made exactly as the old.
So the line is right that TLS never finished, and nothing in it says why. The two likely stories need different cures: something on the Mac holds the connection before Sill has a byte of it (issue #314),
or the device's hello comes, the Mac answers, and the answer is lost on the way back. The force quit may be chance: the report also quit Sill on the Mac just before the one time it worked. No mend is made
on a guess.

**What changed.**
- `TLSHello.Reach` (pure): what came from the other end and what this side wrote, each as nothing, some bytes or a whole hello. `TLSGroupObserver`, the framer below TLS that already reads
  both hellos, tells its box so as it goes (a handful of times a connection, all before TLS is up), and `reach(of:dialed:)` asks it of a connection that never was ready. Nil: TLS never started on it.
- *The Mac* (`DoorPolicy.Reached`, `stallLine`): the minute's line about such connections goes on "How far they got: no byte came (4); a whole hello came and this Mac answered it (1)." When every
  hello came whole, its last sentence is no longer the guess at a firewall but "So no firewall or content filter on this Mac held them on the way in."
- *The device* (`HomeDials`, in DialReport.swift, pure): dials of a saved Mac at home that came to nothing are counted, in memory alone, with the last one's way and how far it got. The next session with that Mac, at
  home or through a VPN as in the report, says it once in the Mac's log through the note that is there for this (`ClientStats.note`): "client iPhone says: 3 dials at home came to nothing before this. The last, 40 s ago over
  Wi‑Fi (en0): connected, hello sent, nothing back; 10.0 s." Kept: a dial that got a connection, and one a person asked for. The reconnect's dials to a sleeping Mac get none and say nothing.
- Nothing on a screen, no switch, no new field on the wire. An older Mac writes the same note; an older device sends none.

**What to read in the next report.** The Mac's "no byte came" beside the device's "hello sent, nothing back": held on the Mac, or lost on the way to it. "This Mac answered it" beside "nothing back": the way back. "This Mac answered it"
beside "the Mac answered the hello, TLS not finished": the device's own TLS, or its next flight, lost.

**The live test's one failure.** `Scripts/door-check/live.py stalls` failed at "three more after the replacement". The test's fault, older than this branch: it opened its fourth silent connection right
after the third, which is the moment the Mac closes the listener and binds the new one, and a port with no listener refuses. It passed before by winning that race. It now waits for the log to say that the
listener is back, as the case before it always did. The host's replacement (`StreamServer.beginSwap`) is untouched here.

**The mutants.** 43 of the 44 touched here were caught on their first run. "How many left out" of door-policy did not compile (its closure used no count), so it proved nothing; it is rewritten and queued.

**Known.** The status menu's "Devices Can’t Finish Connecting" still names the firewall or a filter, whichever story it is: it says "may", and its words were not touched. A note is lost with the app: a device force quit
after its failed dials says nothing of them.

## The stall-run check read the old line (2026-12-30, afternoon)

`Tests/checks/stall-run` reads Door.swift as text, and one of its cases looked for the stalls' count as it was before this branch
gave it how far the handshake came (`reached:`). So that check failed here (1 of 52), and its mutant "W5 the summary without its
sources" applied nowhere. Nobody had run it on this branch: it is not this fix's own check, and GitHub's run was held. Found by a
scan of every draft's mutants for text that is gone from its branch.

The case reads the two lines as they are now (how far it came, then the count), and the mutant the count's. After: stall-run
52 pass, 46 of 46 mutants caught.
