**A second copy of an app streams on the Virtual Display, for 0.7.1 (2026-12-15, branch `fix-071-second-copy` from main at 43765e5; issue #331).** Agent C of the 0.7.1 bug fixes, on Noah's word of 2026-12-15 ("Let's target 0.7.1 for the second copy of an app streaming blank ships fix").

What this branch is: main, then mvanhorn's PR #350 as it stands (head 2ae78baa, merged as is so GitHub shows it merged
when this lands), then the review of 2026-11-12 that was never pushed (local branch `pr350-review`, head 6e81d3fd;
its notes: `2026-11-12-a-second-running-copy-of-an-app-on.md`). That review's round 2 is what ships here: with one copy
of an app running, main's exact path (the app's filter on Sill's display, no extra ScreenCaptureKit read); with
another copy running, Sill's whole display but Sill's own windows and macOS's own interface, cropped to the window,
so the copy's menus, sheets and popovers show as macOS draws them, with no window list to wait for and no restart.
Round 1 (#350's own window list) streamed both copies on Noah's Mac on 2026-11-12, but its menus froze at each
opening (27 restarts in three minutes), which he called not acceptable; round 2 was built for that and never tried.

Merge of the review (68015b0e): CLAUDE.md kept as main's (the review's Layout entry moved to docs/LAYOUT.md),
`destroyDisplay` keeps main's `displays.remove(.stage)` with the review's capture-generation bump, the check's
README the review's, and the capture filter's comment, stale since round 1, says what the filter is now.

Verified here on 2026-12-15: `Tests/checks/stage-capture-windows` 34 checks (20,000 random looks, 0 differ) and 17 of
17 mutants; `swift build -c release` (81 s). Not verified: anything on a real Mac (a synthetic host stages no window);
Noah's try with two copies of TextEdit is in the pull request. PR #497 (a window resized again after a turn)
touches VirtualStage.swift too: whichever merges second settles it.
