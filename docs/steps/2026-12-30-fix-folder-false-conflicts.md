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

## Its first runs: a fault in the new rule, and two registry lines (2026-12-30, evening)

The checks named above had not run when this was written. Run that evening, `folder-sync` failed in 3 of the 6,000 stories, and
`wire-registry` lacked the two new fields' lines (added; all agree).

**The fault.** One person alone renames a file and renames it back, a round between the two. A traced story: the device renames
d to e, the Mac is told to and does, the device renames e back to d. `settle` saw that the Mac has what was new on the device
(e) and took it as agreed on. It did not see that d, agreed on before, was listed on the device no more at the last round and is
on the Mac no more now, so d stayed agreed on. The planner then read both as deletions: d removed on the device, e removed on
the Mac, the file in both bins. On the Mac's side likewise (renamed b to e, back to b, a new e saved): b was removed from the
Mac's folder, whose person alone had changed anything. Before this branch such a rename was undone on the side that made it, the
"came back" this branch is about; so the new rule had a worse case of its own, and its own stories found it.

**The mend.** `close` also notes, for each side, what was agreed on and is listed there no more (`gone`, an empty value in
`macNew` and `deviceNew`: no new field). `settle` forgets an item that was gone from one side at the last round when the other
has none of it now: both let it go, whoever took it there, and what a side holds under that name since is new there. While the
other side still lists it the removal has not crossed, and the plan asks for it again as before. An item missing where it was
sent still says nothing. The safe side throughout: forgetting what was agreed on can bring a file back, never delete one.

**Checked.** Four cases by hand (renamed and back, from each side; deleted on one side and still on the other, from each side)
and six mutants, each caught. `folder-sync`: 503,355 checks, none failing, the 6,000 stories among them. `device-files`,
`file-hub`, `mac-trust`, `sync-notices`, `localization`, `wire-registry`, `repo-rules` hold. Not run here: the other 200
mutants of folder-sync (hours; the board's job runs them), and no real device.
