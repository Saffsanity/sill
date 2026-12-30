**The Sill Folder no longer keeps a file twice when only one side changed it (2026-12-30, branch `fix-folder-false-conflicts` from main at 68619031d).**
Found by reading (the hunt of 2026-12-30), not reported.

- **What happened.** A document saved twice on the Mac within a few seconds, a device connected: "Notes (iPhone).txt" appeared on both sides. A
  file put in and deleted, or renamed, within seconds came back.
- **Why.** The index of what both sides last agreed on moved only when two listings were alike. The Mac sends save 1 and the index still says
  save 0; before the device's next listing (5 s and the transfer) comes save 2. Now neither side holds save 0, which read as changed on both.
- **The mend.** The index also keeps what was new on each side at the last round (`SyncIndex.close`). When the next listings show that an item on one
  side is as the other side had it then, both had it, and that is what was agreed (`SyncIndex.settle`, before the plan). The
  planner is unchanged.
- **What it does not take as proof.** Not a transfer's end: a device says it kept a file even when it left it for the next round, and taken as
  agreed, an edit there would be replaced. Not an item that is missing: "sent, and not there" is sent again, never read as deleted.
  Not two sides that each have what the other had. So a file edited on the side where it has just arrived, within those seconds, is still
  kept twice, and one deleted there still comes back: nothing lost, as before.
- **The file on disk** has two more fields (`macNew`, `deviceNew`), left out by an older Sill, which reads the rest. Nothing on the wire.

**What checks it** (its first runs were still queued when this was written): `folder-sync` by case and over 6,000 random stories of eight rounds with changes at any moment and files that fail to come: nothing taken
from a side that was never on the other; one side alone changed, never kept twice, that side never touched. `file-hub`: the two saves through the Mac's own hub.
