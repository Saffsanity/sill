# Connection Test

Noah, 2026-12-23: "Another thing we should add in a new PR is a detailed connection test right into settings, test each machines
individual internet/wifi connection and connection to each other and anything else relevant, etc, etc. Basically stats for nerds in
a benchmark form."

One tap in Settings, about 20 seconds, one answer ("Good", or "Mac mini’s Wi‑Fi is the weak spot."), what to do about it, and every
figure for those who want them. Built as suggested while Noah slept (2026-12-23); what is his to confirm is in the pull request.

## Where

- On the device: first in Settings › Connection and Security, and "Test Connection…" in the warning Settings shows when the link is
  too slow. All Figures is a page behind the result. Two pages under a menu's: `SettingsMenus.Deep`, each in a `SettingsPager` of
  its own.
- In Sill for Mac: Settings › Devices › Connection Test: Test This Mac… (its link, its router, the internet) and the last test a
  device ran with it.

## What it measures

| Part | Figures | How | Good up to | Fair up to |
|---|---|---|---|---|
| This iPhone | the link, Wi-Fi's generation, iOS's own word for it (iOS 26 on), 20 pings to the router, Low Power Mode, heat, VPN | Network framework, ICMP | 10 ms, nine in ten under 25, 1 of 20 lost; "good" | 30 ms, 60, 3 of 20; "moderate" |
| The Mac | the link and its speed; Wi-Fi's band, channel, width, rate, signal, noise; the pings; Direct Wireless; the firewall; heat | CoreWLAN, what the host knows, ICMP | the same; -67 dBm | the same; -75 dBm |
| Between them | 50 round trips in 5 s, again while the picture runs; the speed each way in 2 s; the share TCP sent again | kind 10, kind 62's padding on the stream's own connection, Apple's transfer report | 10 ms at home, 40 away; nine in ten under 25, 90 away, while the picture moved; the speed: see below | 30 and 90 ms; 60 and 180 |
| The picture | 8 s of a moving page at the stream's size, rate and Quality, a new picture for each frame: the encoder's time, frames sent, encoded, arrived and shown, the time from the Mac drawing it to this screen, all over its steady seconds | `ConnectionTestPicture` into the running encoder; LatencyCode in its corner | 97% of the frames shown | 90% |
| Internet | whether iOS and macOS say they are online | NWPath | both | not judged at home |

First thresholds, to be set from real runs. The whole is the worst part; the one named is the cause (a machine's link before the way
between them before the picture). A router that answers no pings, and any figure not known, is not judged.

### What lowers a verdict

Only what cost something in this test (Noah's fifth run, 2026-12-24: Fair, with 120 of 120 frames there, for 300 of 500 Mbps).

| Figure | Lowers a verdict |
|---|---|
| The picture's frames | under 97% of those sent, in its steady seconds; the first second and one slow second never |
| The speed | never where the picture came whole, or lost its frames in the Mac or at the screen. Frames lost on the way: Fair from half of it needed, Poor over 70%. No picture measured: Fair over 70%, Poor where the Quality needs more than gets through |
| Round trips, how long | over 10 ms at home, 40 away: what a person does shows late |
| Round trips, how even, and lost | by those while the picture moved (without a picture, the still ones); one missing is no loss, it may be under way |
| Router pings, signal, iOS's word | only beside a cost of the way; the Mac tested alone has nothing else, so there they count |
| Heat | only of the machine that limits the picture, or with no picture measured |
| The firewall | always where it keeps devices out: no figure but a setting, and the next connection fails |
| Offline | the internet's own line; the whole only away from home |

Little room to spare is a quiet line under Good: "Carries Extreme at 120 fps, which uses 300 of the 500 Mbps that get through."

**The speed has no ceiling of the test's own.** Its bytes (100 MB each way) end a burst early from 400 Mbps on, 1.6 s in at 500, and
the figure is what came over the time it ran; the 300 MB of the picture are apart and later. No more than 1 MB waits to be sent,
which held 848 Mbps on the same link the same night. The five runs read 621 to 848 Mbps, then 499.7 down and 507.1 up, by the same
code: that is the Wi-Fi at that moment, a sample of under two seconds that moves by a third or more, one more reason not to judge by it.

### What lasts, and what does not

An encoder that had a still picture is slow at first. Noah's Mac (Mac14,9), 2026-12-24, from Sill.log: 23 ms a frame at 2804×1700 and
12 at 1958×1224 as motion begins, 7 ms and 119 of 120 frames once it has lasted. The host gives such a slow session a new one
(EncoderSlowState), after 1.4 s of motion at the soonest: its rule wants 45 frames in each half of its last 2 s. (The log's "out of
83 captured" is that window's average, still at its beginning: 1.4 s of 120 a second over 2 s. The test's picture always changed 120
times a second; its Sent was 120.0.) In his UFO test the encoder grew quick without a new session, within 2.5 s of the first motion.

The picture's bytes were held to 100 MB, which at Extreme and 120 fps (300 Mbps) is 2 seconds: the first runs measured nothing but
that beginning, and said Poor and "Choose Standard resolution". Now:
- 8 s at every Quality at home (300 MB at most, said before the test starts). The test still takes about 20 s.
- **Steady**: the whole seconds that began 3 s or more after the picture did, at least two of them; the middle one of them is what is
  said and judged (one bad second among them is a figure, "slowest second", and no verdict). Both sides do so by one rule
  (`ConnectionTest.pace`), each with its own seconds.
- The first whole second is told apart, "96 fps in the first second", where it had under nine tenths of what lasts.
- A picture too short to be steady (away from home above 16 Mbps) counts if its first second came whole; else it is not judged: "It
  ran too briefly to judge."

### What each line of advice needs

No line without a measured cost, and none the figures contradict. A cost of the way: round trips over the limits above, frames lost
between the Mac's encoder and this device, or, with no picture measured, too little speed (`wayCosts`). The picture's limit (`limit`) is whichever
loses the most frames: the Mac's encoder, the way, or this device's screen.

| Line | Needs |
|---|---|
| Plug the Mac in, or check its cable | a cost of the way, and the Mac's router pings or its signal past their limits (for Test This Mac…, those alone) |
| Turn off Direct Wireless | it is on, the Mac is on Wi-Fi, and the Mac's router is slow to it, round trips are long or jumpy, or frames are lost on the way |
| The Mac's Wi-Fi keeps leaving your network (2026-12-30) | the Mac read of itself as the test began: peer-to-peer Wi-Fi is on, none of its channels is in the network's, and this device's round trips jump (`StreamServer.radioLeaves`); and in the test the round trips or the frames lost show it. Not beside Direct Wireless's line. In place of plugging the Mac in or moving it closer for its slow router, and of restarting the router |
| Move the device closer, or a better signal, or its cable | a cost of the way, and its router pings past their limits or iOS's "moderate" or "minimal"; iOS's word alone is only a figure |
| Let it cool down | hot, and it is what limits the picture (or no picture was measured) |
| Choose a lower Quality by name, 80 or 60 fps, the cable | frames lost on the way, and the Quality needs half or more of what gets through; with no picture measured, over 70%; 80 only where that fits under 70%, and the Mac takes it |
| Restart the router; replug the cable; move closer to the Mac | round trips past their limits with neither machine's link to blame; by the way the two connect |
| Standard resolution, Prioritize Encoding Speed, 60 fps | the Mac's encoder makes the fewest of the frames, and a frame takes longer than its share; only what is not on already |
| 80 fps, before those | the same at 120 fps, of an iPhone whose row has 80, where a frame took no longer than 12.5 ms and the Mac made 80 of them a second |
| Test again when the Mac is less busy | the same with quick frames |
| Choose a lower Quality | frames lost on the way though the speed is plenty |
| Low Power Mode off, 60 fps | on the machine that limits the picture |
| Let Sill through the firewall | the Mac's firewall keeps Sill out |
| Look at the internet connection | a side is not online, and the session needs the internet |

Not to be had: an iPhone's signal, band and channel (iOS gives them to no ordinary app), and any network's name (it needs location
access, which Sill does not ask for).

## What it costs, and what it never does

- Only when tapped: no timer, monitor or socket otherwise (`StreamClient.testProbe` is nil, `ConnectionTestTurn` has no owner).
- At most 500 MB at home (100 for each speed, 300 for the picture at the highest Quality), over the person's own network; 25 MB away, and on cellular data it asks first. Stop, leaving the page,
  closing Settings and a lost session end it at once.
- Nothing leaves the network: no page is loaded, no server asked. The privacy policy stays as it is.
- No encoder of its own. While another device is connected, the Mac is locked, a recording, a file, the camera or the microphone
  uses the connection: no speeds and no picture, and the result says so. Another device's coming ends a running test.
- The Mac's own screen shows none of it.
- Copy Results has no name, no network's name and no address; what the other machine says is held to figures (`Report.cleaned`).
- The last result stays on the two devices (UserDefaults, `Sill.connectionTest`).

## The wire

Kind 62, both ways, its type in the first byte: 1 a device's step (`start`, `down`, `up`, `upEnd`, `picture`, `result`, `end`), 2 the
Mac's answer, 3 padding of 64 KB a piece. Only between a device whose hello and a Mac whose window list say `connectionTest` 1. With
an older Mac the device tests its own side, the round trips and the frames that come; an older device never sees any of it. The Mac
holds the test to its order, bytes and seconds itself. docs/COMPATIBILITY.md has it in full.

The device's frames wait while a speed is measured (`testHolds`) and come back from a keyframe.

## The internet: Noah's to decide

Built: only what the two systems say. It misses a router that is up while its internet is down. The other ways, none built:
a small page of getsill.app loaded once by each side, behind a switch (GitHub, which hosts it, sees the two addresses); macOS's own
`networkQuality` for the Mac (Apple's servers, about 600 MB in 10 s on a fast line); a public speed test service for both. Each would
change the privacy policy.
