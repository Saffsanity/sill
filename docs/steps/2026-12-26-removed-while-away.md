**A device the Mac removed while it was away says so again (2026-12-26, branch `removed-while-away` from main at 8ac07f8).**
Found by the real iPhone app's test of the post-quantum identity (#666, case E18): after the Mac removed the iPhone while it was
away, the iPhone said "‹Mac› disconnected. Sill will reconnect when it can reach it." for ever, and a tap on the Mac's tile dialed
again instead of asking to pair. Measured with 0.7.0 on both sides and with #666 on both: 5 of 6 tries.

Why: the device sends its hello with the last of its TLS 1.3 handshake. The Mac refuses the key (-9825, §7.6 of
docs/home-pairing-plan.md) and closes with that hello unread, which macOS answers with a TCP reset, and the reset takes the refusal
along before the device has read it. What the device hears is "Broken pipe".

What it does now: when a saved Mac's own key answered and the connection was then reset before the Mac said a word
(`DiscoveryPolicy.mayBeRefusal`), the device makes one more connection, pinned to the same key, and says nothing on it
(`StreamClient.askWhyReset`). With nothing unread the refusal arrives whole; the Mac is then marked as removed, the words are said and
the reconnect ends, as for a refusal heard at once. Everything else is as before, and the reconnect goes on meanwhile.

Decided: the reset alone never means "removed", since a network filter on the Mac resets connections as well (#314). At most one such
question in 30 s, since the Mac backs off from a device it refuses often. A Mac that still trusts the device sees a connection that
goes away without a hello. No change on the Mac or on the wire, so it works with every Mac.

Not done: the same loss when the Mac is dialed away from home (the remote door). There the device says that the Mac isn't
accepting remote connections; nothing here changes it.

Verified: see the pull request (the numbers come with the queue's job removed-away).
