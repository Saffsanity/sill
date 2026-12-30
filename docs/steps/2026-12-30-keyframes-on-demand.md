**A whole picture every 30 s of motion, not every 4 s, unless a device leans on them (2026-12-30, branch `keyframes-on-demand` from main at 68619031d).**
Found by four readers in the hunt of this night (perf-mac-video-2, perf-wire-1, perf-ios-video-1, perf-community-4), each confirmed by a second.

**Cause.** `HEVCEncoder` told VideoToolbox `MaxKeyFrameInterval` = fps × 4. Every device that needs a keyframe gets one on demand (it joins, a frame
was dropped, its person comes back, its picture was interrupted), so this one is only for what nobody thought of. It costs every device a late
frame: 437 to 772 KB measured at 3024 wide and 40 Mbit/s (docs/steps/2026-09-25-a-new-session-for-the-slow-state.md) beside about 30 KB for a usual
frame, and 22 to 30 ms in the encoder instead of 9 to 16. Together about 20 to 50 ms late on ordinary Wi-Fi, by arithmetic; far more on a slow link.
4 s was never decided: 30 s was tried on 2026-09-22 and put back "while bisecting the freeze", which had another cause.

**What it does** (`KeyframeRhythm`, pure; the encoder counts, the server says):
- The encoder's own keyframe comes after 30 s of frames.
- After 4 s of frames, exactly as before, while a connected device that takes the picture **leans** on them:
  - it cannot ask for one: from before kind 44 (0.6.0) by its hello, or without a hello (`DeviceGate.asksForKeyframes`);
  - it records the stream (kind 12's `recording`): its video holds the stream's own pictures, and one can only be jumped to from a keyframe;
  - it has waited about 4 s for a keyframe (the server looks once a second), its first one among them. Until now an asked keyframe that the encoder lost with its three retries was
    made good by the next one of the encoder's own, for a first keyframe and for a device away nothing else asks again.

**Decisions.**
- **30 s, not 60 and not never.** From 4 to 30 takes away 13 of every 15; from 30 to 60 would take one more. What it is still for: two holes in the
  iPhone and iPad app 0.8.0, which is with Apple and cannot change, where with Picture Smoothing on (off by default) a decoder's error is not
  followed by an ask (bug-ios-screen 1 and 2 of the same night). Such a picture stays wrong until the next keyframe: 4 s of motion until now, up to 30 with this.
- **Counted in the encoder, not asked for from the sweep.** The forced keyframe falls on the same frame VideoToolbox would have chosen, so a device from
  before 0.6.0 and a recording see what they always saw, and it stands still when the window does.
- **Not by a time limit** (`MaxKeyFrameIntervalDuration`): it would put a whole picture on the first key typed after a pause.
- **HomePacing.calmSpacing and remoteKeyframeSpacingBesideHome stay 4 s.** They were set to the encoder's own interval so that a device that keeps
  losing frames costs one that keeps up no more than the encoder did. Longer would make the slow device wait longer than today; so a slow device beside a
  fast one costs as many as before, and gives none of this gain.
- **The Mac now acts on `recording`**, which until now it only showed. The most a device that says it falsely can do is have every stream as it was before.

**Verified:** see the pull request. Tests/checks/keyframe-rhythm (new), home-pacing's model of a connection on this rhythm, device-gate,
`Scripts/encoder-check/run.sh encoder` E8 (the real HEVCEncoder against a stand-in VideoToolbox), and synthetic hosts on loopback.

**Not verified:** the frame age on a device, before and after; the hardware encoder with a 30 s interval (the device's camera encoder runs with
1,000,000 frames). What a kept picture of a Mac's tile loses: after a connection that drops (not Disconnect, which asks for a fresh
one) the tile shows the last keyframe, up to 30 s of motion old, where it was 4.

## A fault of direct-rest that could no longer be applied (2026-12-30, afternoon)

This branch adds `updateKeyframeLean()` to a device's leaving, in the middle of the lines by which direct-rest's mutant "W6 its
leaving unseen" was found, so it applied nowhere. The check itself held. The mutant now ends one line sooner (still one place in
StreamServer.swift, on main too), so the next line added there does not lose it again. direct-rest: all passed, 35 of 35 mutants
caught. Found by a scan of every draft's mutants for text that is gone from its branch.

## The sound and pacing harnesses' lists (2026-12-30, afternoon)

A sweep of the cross-cutting checks over this branch found `harness-lists` red: StreamServer.swift now names KeyframeRhythm, and
the two harnesses that compile StreamServer from their own lists (Scripts/audio/build.sh, Scripts/pacing/build.sh) lacked the
file. Added to both, at a place no other draft of the night adds a line. After: harness-lists 32 of 32 hold.
