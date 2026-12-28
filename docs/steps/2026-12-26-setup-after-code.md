**The first-time setup after a first opening by a pairing code, and its Desktop page in Set Up Sill Again (2026-12-26, branch `setup-after-code`, pull request #750, stacked on `first-run-desktop`, #726).**
Two reviews named the gap: whoever opened Sill for the first time by scanning a Mac's code never saw the setup (the link ended it for good), and
Set Up Sill Again had no Desktop page. Suggested to Noah and not answered yet: let that first session go on, and show the setup at the next opening.
A draft that waits for his yes. docs/first-run-setup-plan.md, "Who sees it" and "The pages".

- **Built:** `Sill.setup` -1, put off (`SetupPolicy.gaveWay`, `opens`); `SetupMemory.giveWay` and `cameBack`; `SetupFinds` and the found Mac on Find
  your Mac; the Desktop page from Settings as this Mac's own switch (`SetupPolicy.desktopNow`, `SetupRun.write`).
- **An opening is a launch, or a return after a minute.** iOS keeps an app in memory for days, so launches alone would bring the setup at some
  odd time. Less than a minute is a glance at another app. Time asleep counts (`ContinuousClock`; `systemUptime` stands still then).
- **Looked at once Sill is active,** not as it comes to the front: a link that brought it back has arrived by then, and goes first.
- **At its last page a code ends it for good.** That page sends the person to the Mac, whose code they then scan: every question was asked.
- **A file shared into Sill puts it off as a code does:** both come in at the same place, and it had the same gap.
- **From Settings, Continue on the desktops as they are does nothing.** The switch is the Mac's, for all its devices, so passing the page turns nothing.
- **Checked:** `Tests/checks/setup` (643 cases, 51 rules, all 58 text mutants; 27 new or changed compiled faults, tried in one build, all caught),
  `setup-carry`'s rules, `full-rate`, `harness-photos`, `repo-rules`; 753 pages measured off screen on 33 screens, none scrolls.
- **Not run:** the app built whole, photos, the check's own compiled mutants (queued). The link, the going away and the coming back were never
  played on a simulator or a device: Noah's.
