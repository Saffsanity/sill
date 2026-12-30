**A file on its way, a recording's clock, a window's new picture and Stats for Nerds draw only themselves, not the whole stream screen (2026-12-30, branch `stream-screen-calm` from main at 6861903).**
Every view that watches `StreamClient` is made again at each value it publishes, whatever it reads, and the stream screen and about
twenty views in it do. So a file's progress (ten times a second), a recording's clock (once a second), each window's new picture (the
streamed window's every 2 s while it moves, the others' every 6 s) and each of a session's first app icons (119 on Noah's Mac) made
the whole screen again. The picture itself never waits for that; a finger's next move does, since both are the main thread's. It is the
battery audit's A5 (2026-12-23, the last second's figures) for the values that were left.

What changed:
- `ScreenNews.swift`: `News`, one value as an object of its own, and `@Told`, a property that publishes for its owner only when what the
  screen goes by changes (`sameOnScreen`): a transfer's start, phase and end, not its bytes; a recording's phase, not its clock and size.
  `Follows` draws what shows all of it: the files' chip, the recording's light, Settings' two lines of files and its recording row, the
  strip's thumbnails and the held window's card.
- `thumbnails` is `windowPictures`', a `News`: the client publishes nothing for them.
- A session's first icons are published together, a tenth of a second after the first (`Burst`).
- Stats for Nerds: the stream screen held the sampler as a `@StateObject`, which watches it, against its own comment. Now `@State`, as the zoom.

Not changed, on purpose: a window list still publishes `windows` and `active` even when they are as they were. Views read values that
are not published and are set beside them (`hostKeyRepeat`, `aaUse`, `hostStats`), and a list without news is rare.

What leaned on those redraws: nothing found. A still Mac with no recording and no file has had none of them since 0.7.1 (a picture that is
the same is not sent, A4), so a view that needed one would have been stale there already.

Battery: less work, never more; at rest there was none of it and there is none.

How the gain is known: counted, by SwiftUI in a window that is never shown (`Tests/checks/screen-news`): 40 steps of a file made the
screen 40 times before and never now, the chip each time. What one pass costs on a device was not measured (the hunt's guess is 2 to
8 ms): so 2 to 8 % of the main thread's time during a file, less than 1 % during a recording, and one refresh at 120 Hz now and then in every session.

## The quick-widget check read the old line (2026-12-30, evening)

`Tests/checks/quick-widget` reads StreamClient.swift as text for the line that keeps a larger app icon, and this branch turned
that `if` into a `guard` (the icon waits with the others that come in the same moment). So one of its rules failed here (35 of
36). Nobody had run it on this branch; a run of every check over the night's drafts merged together found it. The rule reads the
line as it is now. What it protects is unchanged, and wider: a larger icon still waiting counts too. After: quick-widget 100
passed, its rules 36 of 36.
