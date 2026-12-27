**A second running copy of an app on the virtual display (2026-11-12, mvanhorn's PR #350 with the review's
changes on `pr350-review` from main at 936d627, main at 919e05a merged in; issue #331).** A user's mail: two
copies of Claude (one bundle identifier, each with its own Application Support folder) ran at once; with Virtual
Display on the second copy's thumbnail streamed blank while the first streamed, and with it off both streamed.
Host only, no wire change.
- The cause (strong evidence; Noah's test of 2026-11-12 saw both copies stream with the fix): the stage captured its
  display with `SCContentFilter(display:including:[app])`, and ScreenCaptureKit's app filter goes by the bundle
  identifier (replayd turns it into `includedBundleIdsSet` in `+[SCScreenCaptureSession
  createContentFilterFromDictionary:…]` and has `-[SCContentFilter(Internal) deserializeApplications:bundleIDs:]`;
  SkyLight's `SLContentFilter` takes `includedApplications` and `includedPIDS` apart; the SDK header says only "all
  windows owned by the passed in SCRunningApplications"), so one process stands for the identifier and the other
  copy's windows are left out. Off the virtual display a window is captured by itself (`desktopIndependentWindow`).
- The rule (`StageCaptureWindows`, pure, `Tests/checks/stage-capture-windows`): the selected window's process the
  only copy of its app (no other process of its bundle identifier, compared in any case, among LaunchServices'
  copies, `NSRunningApplication.runningApplications(withBundleIdentifier:)`, or owning a window on screen; an empty
  identifier never groups): its app's filter, main's (`.application`); a window with no owner, itself alone, main's
  (`.window`); another copy running: the whole of Sill's display but this process's own windows and macOS's own
  interface (`.display`, `leavesOut`: Sill's process and CatalogWindows.systemInterface's bundle IDs: the wallpaper's
  owner, so the window's corners stay the stream's black, the Dock, Stage Manager, Control Center, the menu bar's
  extras, notifications, the screenshot tools), cropped to the window as ever.
- Why the display (Noah's test of 0.6.1 (1443), 2026-11-12, #350's window list): a context menu of the second copy
  waited for the catalog's next look and froze the stream at each restart, 27 in three minutes, "not acceptable,
  needs to be fixed". The display's capture shows whatever the copy opens (menus, popovers, tooltips, sheets, a
  sandboxed copy's Save panel, an input method's candidates) the moment macOS draws it, with no list to keep and
  no restart; nothing else lives on Sill's display (the stage's eviction scan). Weighed (the review): a list changed
  in place with `SCStream.updateContentFilter` (no restart, but a look first, and against the house's rule since
  `updateConfiguration` wedged a running stream on macOS 27: measured in a scratch probe for Noah, not used).
- Staging (`VirtualStage.captureFilter`, normal and full screen alike): one copy or no owner: exactly main's path
  (the catalog's window, `resolveWindow`, and its filter; no ScreenCaptureKit call of its own); another copy: a
  bounded look at every app (failed: `captureContentUnavailable`, and the real window streams, as after any staging
  failure), with one line, "Virtual display N: another copy of ‹app› is running, so window W is captured with the
  whole display but Sill's and macOS's own windows (K apps left out), not by its app".
- Kept current (#350's glue): each catalog poll (2 s) while a window is staged judges the look again
  (`captureMembershipChanged`, only a look begun after the staging's); only a second copy starting or quitting
  changes the judgement, and that restarts the source through `select` once, never a running SCStream's filter;
  `captureGeneration` (bumped by `prepare`, `releaseWindow`, `destroyDisplay`) and `pendingStageCaptureRefresh` drop a
  poll's restart once the stage is released or replaced or the host quits, and judge a poll that landed mid-switch
  after it; never while locked or off console (`lockAllowed.virtualDisplay`).
- The review's changes (2026-11-12, commits of their own on `pr350-review`, the PR's own commit untouched): one copy
  back on main's path (#350 read every window at every staging, and a failed read sent the window home); the copies
  from LaunchServices at staging and at every poll, not the look's `applications`, which follow its windows (with the
  other copy hidden, minimized or with no window open the two judgements disagreed, and a copy with no window was
  missed); after Noah's test the display's capture for two copies in place of #350's window list; the check (34 cases,
  20,000 random looks) and its mutants, its README row, CI's mutants matrix, docs/DEVELOPMENT.md.
- Known, for Noah's call (docs/DEVELOPMENT.md, Known limitations): with two copies, another app's window that lands
  on Sill's display shows in the stream until the stage's eviction scan sends it home (at staging and at a device's
  covered click), where the app's filter hid it; a system process outside the list (a new one in a later macOS)
  would show if it drew on Sill's display; the window's sound still goes through its app's filter on the main
  display (unchanged: replayd's audio taps take process lists, so it is likely the right copy's, unmeasured).
- Verified (2026-11-12; sill-handoff's `triage/2026-11-12/pr350/REVIEW.md` has every number). Before Noah's test, on
  #350's window list: the PR's check 13 of 13 and CI green on it, the review's 18 cases and 14 mutants, `run-all.sh`
  all 69, the lock-check gates, 0.6.1 (1443) built; Noah's test of 1443 (both copies stream, the Save sheet shows, the
  menus' restarts). The display's capture, on the head with main 919e05a merged (a3b79574): the check 34 cases and
  20,000 random looks, 17 of 17 mutants; `swift build -c release`; `run-all.sh` all 72 (stage-release 847,
  desktop-displays 140, repo-rules 10 of 10); the CLI's output against main's (919e05a, `git archive`), idle 35 s and
  with a test client, masked and sorted: identical but the `[1s]` lines and the idle heartbeat's timing (the idle path
  runs nothing of this branch: the catalog polls only with a device); `Scripts/lock-check/live.py` on loopback test
  hosts: poll 42, start 4, paired 6, view 26 of as many; 0.6.1 (1484) built release-signed, never launched. Not run:
  anything that captures this Mac's windows or makes a display (the stage's capture with two copies is Noah's test);
  the scratch probe of `updateContentFilter` (probe/ in the review's folder), which waits for no device on Sill.app.
- **Untested, for Noah:** sill-handoff's `triage/2026-11-12/pr350/test.md` with 0.6.1 (1484): with two copies of
  TextEdit (the second with or without a window), a context menu and its Font submenu, a sheet, a tooltip of the
  streamed copy at once and with no freeze, the Save sheet, the window's corners black, one copy quit while the other
  streams (one short restart), one copy alone as before.
