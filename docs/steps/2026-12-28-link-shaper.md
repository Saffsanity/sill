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

What it found, in the first runs (2026-12-28, the working tree's real StreamServer in the pacing harness, fake frames, 40 ms;
main's home rules unchanged). THE DROP IS REAL, on this link: at 0.5 Mbit/s for any picture, up to 2 for a Retina one. At
home, 119 icons and the lists (0.7 MB) go before the first picture:

| At home, 60 fps | 0.5 Mbit/s | 1 Mbit/s | 2 Mbit/s |
|---|---|---|---|
| a window (250 KB first picture) | dropped at 10.2 s, no picture ever | picture at 9.0 s, then 5.7 s behind | picture at 4.5 s, 2.6 s behind |
| Pro at Retina (1.5 MB) | dropped at 10.5 s, no picture ever | dropped at 9.9 s, no picture ever | dropped at 8.0 s, no picture ever |

Each dropped device connected again 3 s later and was dropped again: four connections in 40 s. 2 % loss moved these by at most
0.3 s; it costs more in how far behind (6.2 s at 1 Mbit/s, 3.5 s at 2). The lines were "too far behind (… its oldest frame
waiting 10 s)" (Backlog.ceilingWait) at 0.5 and "not draining for 4 s" (Backlog.deadAfter) at 1 and 2.

With a send buffer of 512 KB instead of 128 (macOS may grow its own) the same drops: the window at 0.5 Mbit/s at 9.2 s and
Retina at 1 Mbit/s at 8.0 s, both without a picture; Retina at 2 Mbit/s had its first picture at 9.7 s and was dropped at 13.4.

Streams below Low (30 fps, a keyframe of 56, 75 or 90 KB every 4 s), first picture / how far behind (the median), no loss and
2 % lost; none was dropped:

| Stream | Away, 1 Mbit/s | Away, 2 Mbit/s | At home, 1 Mbit/s | At home, 2 Mbit/s |
|---|---|---|---|---|
| 0.5 Mbit/s | 0.9 / 0.1 s; 1.3 / 0.2 s | 0.7 / 0.0 s; 0.7 / 0.1 s | 7.4 / 0.0 s; 7.5 / 0.1 s | 3.7 / 0.0 s; 3.8 / 0.0 s |
| 0.75 Mbit/s | 1.1 / 0.3 s; 1.3 / 0.3 s | 0.8 / 0.0 s; 0.8 / 0.1 s | 7.6 / 1.0 s; 7.7 / 1.3 s | 3.8 / 0.0 s; 3.9 / 0.1 s |
| 1 Mbit/s | 1.2 / 1.9 s; 1.2 / 2.1 s | 0.9 / 0.0 s; 0.9 / 0.2 s | 7.7 / 1.8 s; 7.9 / 1.9 s | 3.9 / 0.0 s; 3.9 / 0.1 s |

One run of each, so a tenth of a second between two of them says nothing. No sound was sent with them.

Verified, and not: the pull request's description.
