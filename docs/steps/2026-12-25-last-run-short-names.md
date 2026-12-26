**The log's "Last run:" line cuts a call's name at 110 characters (2026-12-25, branch `last-run-short-names` from main at 6f4f3c6).**

When Sill for Mac did not quit, the next launch says how the last run ended, with macOS's crash report in one line (`LastRun`,
#380). A Swift closure's name in such a report can have hundreds of characters, and up to fourteen calls are named, so the line
could fill a screen. Each name is now cut at `nameCap`, 110 characters, with "…". Written on 2026-12-22 on `bugs-guards` (#592)
from this Mac's real reports, after that branch's last push, so main never had it.
