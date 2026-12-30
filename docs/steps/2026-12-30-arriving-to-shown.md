**Stats for Nerds and the Mac's log say how long a frame takes from arriving to the screen with iOS's own layer too (2026-12-30, branch `arriving-to-shown` from main at 6861903).**
The device's own part is most of the delay (17 to 28 of about 31 to 37 ms, estimated on 2026-12-30), and had no number from a real session: only
Picture Smoothing's renderer knew when a frame showed, and it is off unless chosen. iOS's layer does say it, in a call Sill makes once a second already
(`loadVideoPerformanceMetrics`): `totalAccumulatedFrameDelay`, how long after the time each frame was given it showed it, all together. With Even
Motion that time is up to 25 ms after the frame came, so iOS's figure alone would read about 4 ms and look wonderful. Sill gave the time, so it adds it:
the time less the arriving, and iOS's lateness, each on average over the frames between two readings (`FramePace.Second.toShownMean`).

Where it shows: Stats for Nerds' row about this device's screen, "arriving to shown 24.1 ms on average" (English in every language, as the panel's
other figures), and `ClientStats.showMs`, without `showMaxMs`, so no new field: a Mac that reads it says ", on screen in 24 ms". On main no Mac prints
that line yet; the draft with the Mac's second line (#840) does.

Left out: a second in which a frame had no time to show (the first after a still picture: it goes at once), before iOS 17.4, and where
iOS's total starts from 0 again. It ends at the refresh iOS names, not at the light of the screen. Whether iOS counts to the refresh's start is Apple's word, not
measured here.

Also in iOS's answer and not used: how many frames went to the screen its quickest way. Apple says that is only for full-screen frames.

Cost: one more figure of an answer that was read anyway, and three additions a frame. Nothing at rest.
