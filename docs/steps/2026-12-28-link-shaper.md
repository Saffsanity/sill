**A slow, late and lossy link inside the test host (2026-12-28, branch `link-shaper` from main at d46c44f).** For tests
only: nothing a person has changes.

What was missing: Scripts/pacing's relays make a link slow, late or dead, never lossy, and had no case at home under 4 Mbit/s.
And a relay cannot answer the question at hand, whether the Mac drops a device 8 to 11 s after it connects on a weak link at
home: its loopback sockets take 0.3 to 1 MB from the host at once (bottleneck.py measured it), 5 to 16 s of a 0.5 Mbit/s
link, while HomePacing and Backlog go by what the connection has taken.

What it is: `SILL_TEST_LINK=down=1,delay=40,jitter=10,loss=2,seed=1` (docs/BUILD-AND-RUN.md has every word of it) puts
`TestLink` between StreamServer and each device's connection: `Client.send` and `Client.receive` are the connection's own,
or the link's. Only on a `--synthetic` host with SILL_TEST_LOOPBACK=1; any other says one line and has none. A send is
"taken" when the made-up send buffer has it (128 KB, macOS's net.inet.tcp.sendspace), and its bytes go over loopback when
the link would have brought them. Nothing of the Mac's own network is touched.

Decisions:
- Lost bytes cannot be left out of a TCP stream, so a loss is what TCP makes of it: the segment is sent again a round trip
  later, what follows it waits, and the window shrinks (RFC 9438's numbers for a short path). In virtual time, so the check
  runs hours of link in milliseconds.
- The pacing harness has the same link (`--link`, RELAY=none), so its weak cases need no relay: `run.sh --weak` and
  `--below-low`, with their own table in summarize.py. They compare with no base (main has no TestLink) and have no gate:
  they record.
- A goodbye goes through the link too, or it would land in the middle of a frame.
- Left out: the TLS handshake and the hello read before a device is served, two devices sharing one link, and macOS growing
  its send buffer by itself (it may, to 4 MB; `buffer=` tries other sizes).

Verified, and not: the pull request's description.
