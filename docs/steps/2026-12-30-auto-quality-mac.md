**Automatic Quality, step 2: the Mac runs it, off for everyone (2026-12-30, branch `auto-quality-mac` on `auto-quality-rule`, #887).** On a connection slower than the Quality picked, the running
encoder's bits follow what the connection carries: 60 pictures a second about 0.03 s old where there are 10 and a third of a second today (Balanced on 10 Mbit/s, the real server on loopback).
docs/auto-bitrate-plan.md, "Built", has the table.

- **`HEVCEncoder.setAverage`**: the average alone, told to the session on the encode queue before the next frame; a session that replaces a slow one, made with the whole bit rate, is told it too. No restart, no
  keyframe. `holdOff`: nothing is encoded while what waits crosses, then the last picture captured meanwhile.
- **`StreamServer.readLinks`, `onLinkSecond`**: a device's connection is read only while it is asked for (`pendingBytes` tells a closure that is nil else).
- **`AutoBitrates`**, pure (the same check): each device's rule; the slowest whose device looks decides for the one stream; another Quality or Resolution is tried whole; a window picked keeps what is known.
- **The coordinator** gives each second to the rule and the bits to the encoder, and one line to the log at each step ("Quality: 15 → 6.9 Mbps for iPad (late, the connection carried about 9 Mbps).").

Decisions:
- **Off, by a hidden setting** (`Sill.autoQuality`), not by a field on the wire as Automatic Frame Rate is: Quality is the Mac's one setting for every device, so there is nothing a device must say; and the
  plan's question of a switch, and where, is Noah's. Nothing sets the key, so new and old users alike have it off.
- **From main, not on #812**, though the plan puts it after: each merges without the other, and they merge together without a conflict (tried). The order of the two rules (the bits first, then the rate) is not built.
- **Nothing is held back beside a second device that looks**: its picture would stand still for the slow one's queue.
- **A device's share under DevicePace is not reckoned**: one that is sent 60 of 120 frames has the stream softer than it needs.

Verified: the pull request (#888) says, with numbers; Scripts/auto-quality-check/live.py 7 of 7 on the real coordinator (Low on 1.2 Mbit/s: 14 pictures a second sent without it, 53 with it). Not: the hardware encoder with these steps in Sill itself, a device, a real network, HDR, sound beside it, two devices.
Untested for Noah: the pull request's trial.

Mended 2026-12-30 after GitHub's first run (its second part of the pure checks failed): the hidden setting
`Sill.autoQuality` had no line in the wire's registry (`Tests/checks/wire-registry/registry.tsv`), and the audio
test's list of the Mac's files (`Scripts/audio/build.sh`) lacked `AutoBitrate`, which `StreamServer.swift` now needs.
Both added; `wire-registry` agrees and `harness-lists` holds (32 of 32). The audio list's line stands after DevicePace,
not after TestLink where Automatic Frame Rate's branch adds its own, so that the two merge by themselves. The pacing
test's list has both branches' lines at one place: whichever merges second resolves that by hand, keeping both.
