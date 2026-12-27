**The Sill Folder no longer takes a folder it cannot read for an emptied one (2026-12-25, branch `sync-unreadable-folder` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (host finding 2), confirmed in main by an audit on 2026-12-25: a folder
inside the Sill Folder that could not be listed (its permissions, a read error) was listed as empty, so the other side
removed its copies of all it held (to Removed from Sill Folder on the device, to the Trash on the Mac). The same code runs
on both sides, so both had it.

The rule now: what cannot be read is not known, never empty and never deleted (docs/files-sync-plan.md §4).
- `SyncDisk` reads a folder's names itself (`names(in:)`, `readdir`), so a reading that fails half way is known from its
  end; FileManager's listing does not say one.
- A folder that cannot be read is held back whole (`Listing.held`, as a file already was): not listed, named, counted in
  `unreadable`; the folder it is in says `leftOut`. An item whose look fails for another reason than "not there" the same.
- The Sill Folder itself unreadable is `Listing.unknown`: never sent, never planned from. The Mac refuses the round with
  `cantRead` (the reason and its line were there), the device says its own `unreadable`; each looks again every 30 s or as
  the folder changes. A folder unreadable has no digest, and the look at the folder (`signature`) moves once it can be read.
- The planner already left a held path and all under it alone: nothing changed there, nothing new on the wire.

Words: the device's line counts items, not files ("1 item can't be read now and syncs once it can."), and says "The Sill
Folder can't be read now, so nothing syncs until it can." for the folder itself, here or on the Mac (it said "A file in
the Sill Folder"). The Mac's log the same.

Verified: `folder-sync` (the new part: unreadable whole, its items not to be looked at, a reading failing at once and
after three names, the Sill Folder itself, both ways of looking, a plan from each listing with either side as the one that
looked, a folder really emptied still deleted there), `device-files` (this device's own code against the Mac's own hub over
loopback: each side's folder shut and opened again, its files still on the other side, the sync going on).
Not verified: the new mutants (listed, their patterns found once each; heavy work waited for Noah's test), a real lost
permission on an iPhone, a disk that really fails.
