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
| Between them | 50 round trips in 5 s, again while the picture runs; the speed each way in 2 s; the share TCP sent again | kind 10, kind 62's padding on the stream's own connection, Apple's transfer report | 10 ms at home, 40 away; the Quality needs under half | 30 and 90 ms; 70% |
| The picture | 8 s of a moving page at the stream's size, rate and Quality: the encoder's time, frames sent and shown, the time from the Mac drawing it to this screen | `ConnectionTestPicture` into the running encoder; LatencyCode in its corner | 97% of the frames shown | 90% |
| Internet | whether iOS and macOS say they are online | NWPath | both | not judged at home |

First thresholds, to be set from real runs. The whole is the worst part; the one named is the cause (a machine's link before the way
between them before the picture). A router that answers no pings, and any figure not known, is not judged.

Not to be had: an iPhone's signal, band and channel (iOS gives them to no ordinary app), and any network's name (it needs location
access, which Sill does not ask for).

## What it costs, and what it never does

- Only when tapped: no timer, monitor or socket otherwise (`StreamClient.testProbe` is nil, `ConnectionTestTurn` has no owner).
- At most 300 MB at home, over the person's own network; 25 MB away, and on cellular data it asks first. Stop, leaving the page,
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
