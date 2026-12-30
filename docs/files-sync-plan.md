# The Sill Folder: one folder kept in sync between the Mac and a paired device (first try)

Noah, 2026-12-15, asked whether "bi-directional files sync" meant sending both ways or a synced folder: "Both
options are good! I mean sending both ways but let's try both." Sending both ways is draft #417 (files and photos
from the Mac to the device). This is the second option, as a draft of its own on top of #417, so the two can be
tried side by side. It is a first try: a small, checked core with its switches, not a wide feature.

Status: built on branch `files-sync` (step file `docs/steps/2026-12-15-files-sync.md`), a draft on top of #417.
Nothing here is merged.

## 1. What it is, in a person's words

Turn on **Sync the Sill Folder** on the Mac and on an iPhone or iPad. A folder called **Sill Folder** then holds
the same files on both: in the Mac's home folder, and in the Files app under On My iPhone › Sill › Sill Folder. Put
a file in on one side and it appears on the other; change it, rename it or delete it, and the other side follows,
while Sill is connected. When both sides changed the same file, both copies are kept. Nothing is deleted for good:
a file deleted on one side goes to the Mac's Trash, or on the device to Files › Sill › Removed from Sill Folder, and since
2026-12-21 so does the version a change replaces (§3, 3a). A device syncs only with a Mac it paired with, by its own record
(docs/COMPATIBILITY.md, "What a device does for a Mac it has not verified"), and a Mac plans a device's listings a second apart.

## 2. What the platforms allow (read 2026-12-15)

**iOS.** Sill runs only while it is open, or while Stay Connected in the Background keeps its session (the audio
or Picture in Picture background modes already in the app; no new background mode). So the folder is in sync only
while a session runs: a file changed on the device while Sill is closed goes across at the next connection. There
is no file provider extension (that would be a new target, a new entitlement and App Review's questions; not for a
first try). The folder lives in the app's own `Documents` (`Documents/Sill Folder`), which the Files app shows as
On My iPhone › Sill because Info.plist already has `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`
(added by the files work for Documents › From ‹Mac›). No new Info.plist key, no permission. iOS has no Trash for
an app's own files that Apple documents for this (`FileManager.trashItem` is documented for iOS 11 but where it
puts an app container's file is not), so a removed file goes to `Documents/Removed from Sill Folder`, which Files
shows beside it.

**macOS.** Sill for Mac is not sandboxed. The Desktop, Documents and Downloads folders are protected by macOS's
privacy rules (a prompt, or an Open panel's grant); the home folder itself is not. So the default is
`~/Sill Folder`: Sill makes it, and macOS asks nothing, at this launch or any later one (a folder Sill made in
Downloads at an earlier launch is the files plan's open question §16, so it is avoided). Sill for Mac's Settings
has Show in Finder for it. No folder chooser in this try, so no new permission and no new row in Settings ›
Permissions (AGENT-RULES 16): a chooser that lets the person pick a folder in Documents or Desktop would add one.
A removed file goes to the Trash (`FileManager.trashItem`), which needs no permission.

**The wire.** #417's transfer (kind 49 for the talk, kind 34 for the bytes) carries the files as it is: an offer,
an answer, parts within the receiver's window, each file's SHA-256, done or cancel. What a sync needs beyond it is
small and fits kind 49's design (an `op` is a String, and an op a build does not know is ignored): three ops and a
few optional fields. **No new message kind**, so nothing is taken from `next/KINDS-IN-FLIGHT.md`.

## 3. Decisions, each with its default (Noah's to confirm)

| # | Question | Default taken | Why |
|---|---|---|---|
| 1 | One folder for all of a Mac's devices, or one for each pair | **One** `~/Sill Folder` for all; each device keeps one `Sill Folder` | one place to look on each side; each pair keeps its own record of what it last agreed on, so a second device fills in from the Mac |
| 2 | Both sides changed a file | **Keep both**: the Mac's copy keeps the name on both sides, the device's copy is renamed `‹name› (‹device›).‹ext›` on both | nothing is lost; the Mac's file stays where its person left it |
| 3 | A deletion | **Follows to the other side, recoverably**: the Mac's copy to the Trash, the device's to Removed from Sill Folder; only when the other side's copy is unchanged since they last agreed, else the changed copy is kept and comes back. A folder made anew (or replaced) deletes nothing on either side | nothing is lost by surprise; a deleted or replaced folder is not read as "delete everything" |
| 3a | A file changed on one side only (2026-12-21) | **The old version is kept too**: when the other side's file takes its place, the one that was there goes where a deleted one does, under its own name (SyncDisk.place: the two change places in one move, so the folder never lacks the file; one saved here in that moment goes back, whether or not the old version is kept). Not a step of one edit: a version that itself came from the other side less than ten minutes before is not kept, so a document that saves itself every half minute leaves one old version, not a hundred. What was made or changed on this side is always kept | the review of 0.7.1's test build: a deletion could be undone, a change could not; and the folder it fills is one the person empties |
| 4 | Size limit, what is left out | Files up to **2 GB** each, **1,000** items a side (files and folders; §11); left out: hidden files (a name starting with a dot), packages, folders more than 8 deep (§11), links (never followed), aliases, names Sill would have to change to keep (`/`, `:`, invisible characters), and what is over the limits. What is left out is counted and said | small, and every limit says why |
| 5 | While the Mac is locked | **Never**, as the files work: the list leaves `sync` out and a sync message is refused | the files work's rule |
| 6 | Names | Mac: **Sync the Sill Folder with Devices** (Settings › General, the Files section), folder `~/Sill Folder`. Device: **Sync the Sill Folder** (Settings, the Files rows), folder On My iPhone › Sill › Sill Folder | plain words, the folder named by what it is |
| 7 | Defaults of the switches | **Off** on both sides; both must be on. The Mac's off-switch stops it for every device at once | Noah's rule for new behaviour |
| 8 | A device paired with two Macs | Its one Sill Folder syncs with each (files reach the second Mac through it) | no Mac identity to keep on the device in this try |

## 4. The design on one page

- **No clock decides.** Each side lists its folder: each file's name, size and SHA-256 (a hash cache keyed by the
  file's inode, size and change times saves re-reading; a time is only a cache key, never which copy is newer).
  The Mac keeps, for each device, the **index**: each file's SHA-256 as both sides last agreed, plus a token for
  each side's folder. A three-way comparison (the index, the Mac, the device) decides each file.
- **The Mac decides; the device does what it is told, checked.** The device sends its listing (`syncList`); the
  Mac lists its own, plans (`SyncPlanner`, pure), does its own renames and removals, answers with the device's
  steps (`syncPlan`: rename, remove, send), and offers the files the device lacks (an `offer` with `sync`). The
  device does its steps, then offers the files the plan asked for. Every step names the SHA-256 the file must
  have now; a file changed in between is left for the next round.
- **The index moves only on agreement.** After a round the index records a file only where both listings agree
  (same content), forgets one only where both lack it, and keeps the rest. A transfer that fails changes nothing.
- **What cannot be read is not known, never empty and never deleted** (2026-12-25). A file or a folder that is there
  but cannot be read now (its permissions, a read error, also half way through a folder's names) is held back by name on
  its own side: nothing is done to it, or to the other side's copy of it and of all it holds, what was agreed on it is
  kept, and the device's line counts it ("1 item can't be read now and syncs once it can."). When the Sill Folder itself
  cannot be read there is no listing and no plan: the Mac refuses the round (`cantRead`) or the device sends none, and its
  line says so. The next look that can read goes on. A folder made anew or replaced has another token, so it deletes nothing.
- **Rounds.** The device lists when a session starts (and the Mac's list says `sync` 1), when the Mac asks
  (`syncAsk`: its folder changed, or a round's transfers ended), when its own folder changed (looked at every 5 s
  while connected), and once a minute. One round at a time for each device; a round whose plan is the same as the
  last two in a row asks for no next round (a file that cannot be read never loops).
- **A file the device cannot take waits, and the others go** (2026-12-30, `SyncUnfit`). A round's files are one transfer,
  which ends at the first that fails, and the device lists again by itself after each: so one that did not fit was sent
  again for as long as the device was connected, and no file after it ever arrived. Now the device's next listing says
  which one failed. After `noRoom`, no file at least as large goes for 10 minutes (an hour, once one has waited and still
  did not fit); after `cantSave`, not that file's same content for 10 minutes; a file that ended a transfer, one that changes while it is
  read too, goes after the others from then on. Kept for the connection alone: a new one tries at once. The files that
  wait are counted in the plan's `skipped`, so the device's line never says all is in sync without them.
- **New files are read first, a second at a time** (2026-12-25). The Mac's folder is read on the queue that carries every
  file transfer. When it holds files not hashed yet, they are read in slices of about a second (one file at least), the
  queue's other work between them; the listing that asked is answered `busy` meanwhile, and its device is asked to list
  again (`syncAsk`) once they are read. Its next listing is planned whatever came since.
- **The transfer is #417's.** The same window, acks, hashes, staging and cancel. A sync file is staged in the
  folder's hidden `.Sill Incoming`, checked against the SHA-256 the plan named (so a file changed while it was read
  is never kept), and moved into place only if the file there is still what the plan saw (absent, or the SHA-256 of
  `base`); on the Mac it is marked as downloaded (quarantine, Where from) as every file from a device is.

## 5. The protocol (all in kind 49)

| What | Where | Meaning |
|---|---|---|
| `Hello.sync: Int?` | device → host | 1: this device takes the sync ops (`syncPlan`, `syncAsk`, an offer with `sync`). Nil from every device before |
| `WindowList.sync: Int?` | host → device | 1: the Mac's Sync the Sill Folder with Devices is on; 0: off. Left out by hosts before, by a host without an identity, and while the Mac is locked or off console (LockPolicy.list, as `files`) |
| op `syncList` | device → host | `folder` (the device folder's token), `entries` [{`name`, `size`, `sha256`}], `skipped` (how many it left out) |
| op `syncPlan` | host → device | `steps` [{`op` rename, remove or send, `name`, `to`, `sha256`}], `skipped` (the Mac's), or `reason` alone (refused: `off`, `notPaired`, `locked`, `busy`, `rate`) |
| op `syncAsk` | host → device | list again |
| `offer` + `sync: true` | both ways | each file's `name` is its name in the folder; `sha256` the content the plan named; `base` the SHA-256 the receiver's file must have now ("" none) |

- A device sends `syncList` only to a host whose list says `sync` 1, on a session whose kind 16 says
  `sessionPaired`, with its own switch on; a host sends `syncPlan`, `syncAsk` and sync offers only to a device
  whose hello said `sync` 1 and that sent a `syncList` on this connection. An older peer is never sent any of it,
  and an op it does not know is ignored anyway (kind 49's rule).
- A sync offer from the device is taken only if every file in it is one the current plan asked it to send, by
  name and SHA-256; anything else is refused `declined`. A sync offer from the Mac is taken by the device without
  asking (its person turned the switch on), only while its switch is on.
- `SillProtocol.current` stays 1. The compatibility floor's rules hold: additive fields, no kind, no enum case an
  older peer decodes (`op` and `reason` are Strings on the wire).

## 6. Names from the other side (security)

A peer is never trusted with a path. A name is taken only if it is one component Sill would keep as it is
(`SyncNames.valid`: `FileNames.clean` of its NFC form is itself, so no `/`, `:`, NUL, control or invisible
character, no leading dot, not empty, at most 200 bytes), and it is used only as one name inside the folder. Every
file is opened with `O_NOFOLLOW`, every check is `lstat`, a link or a folder in the folder is left out and never
replaced, read or followed; moves into place are `renamex_np` inside the folder (`RENAME_EXCL` when the plan saw no
file there). Case: the Mac's volume ignores case and a device's may not, so files are matched by their NFC
lowercased name, and a side that has two names that differ only by case syncs the first and leaves the other out.
A hostile peer's listing, plan, steps and offers (`..`, `/etc/passwd`, `a/b`, a link's name, a name with a NUL) are
checked by the pure check and by the loopback gate's hostile case: nothing is read or written outside the folder.

## 7. What is built (files)

- `Sources/StreamProtocol/SyncPlanner.swift` (pure): the wire's entries and steps, `SyncNames`, `SyncPlanner`,
  `SyncIndex`, `SyncPolicy`, `SyncCopy`. Checked by `Tests/checks/folder-sync` with mutants.
- `Sources/StreamProtocol/SyncDisk.swift` (Foundation and CryptoKit, both apps): listing a folder, the folder's
  token, a rename, a removal and a move into place each checked against the SHA-256 the plan named, links never
  followed. On the Mac it looks with `lstat` and keeps a hash cache keyed by inode, size and change times; on the
  device it looks with FileManager's attributes of an item (type, size, file number) and keeps no cache, because the
  stat family and file dates are required-reason APIs the app's privacy manifest does not declare (ITMS-91053,
  `Scripts/release-ios.sh`): so the device reads every file of the folder at each listing, and lists on a change of
  names, sizes or file numbers, when the Mac asks, and every 5 minutes. Declaring reason C617.1 ("files inside the
  app container") would let it cache: Noah's question. Checked by the same check on a scratch folder, both ways.
- A listing is sent (or planned from, on the Mac) only when it is complete: a file the folder syncs that cannot be
  read now (another app writing it, a file protected while the device is locked) or more than 1,000 files stops the
  round with its reason, because a file missing from a listing would read as deleted.
- `Sources/StreamProtocol/Files.swift`, `Compatibility.swift`, `Switcher.swift`: the ops and fields above.
- `Sources/SillHost/FolderSync.swift`: the Mac's side on FileHub's queue: the round, the index on disk
  (`~/Library/Application Support/Sill/Sync`), the folder looked at every 5 s while a device syncs; FileHub carries
  the files.
- `Sources/SillHost/FileHub.swift`, `FileStore.swift`, `StreamCoordinator.swift`, `HostConfig.swift`,
  `LockPolicy.swift`: the switch (`syncFolder`, off), the list's `sync`, a sync offer's way in and out.
- Sill.app: the switch and Show in Finder in Settings › General's Files section.
- The device: `iOSClient/DeviceFiles.swift` (the device's rounds: its listing, the plan's steps, a sync offer in and
  out, never on the chip), `StreamClient+Files.swift` (the switch `Sill.syncFolder`, the list's word, the line),
  `StreamClient.swift` (the hello's `sync`), `HostSettingsPanel.swift` (the switch and its line under the Files rows).
  No new file, so no pbxproj entry; no new Info.plist key; no new permission.
- Test hooks (TEST ONLY, a test host): `SILL_TEST_SYNC_DIR=<dir>` (the switch on, this folder; the index in
  `<dir>.index`, removed files in `<dir>.removed`, never the Trash). The test client: `Scripts/sillclient.py
  --sync-dir=DIR` plays the device. `Scripts/files-check/live.py OUT sync` is the loopback gate.

## 8. What is left after this try

A folder the Mac's person chooses (and its permission row); the menu's line for the folder; a status
line richer than counts; file provider integration on iOS (the folder in sync while Sill is closed); hashing off
the files queue for very large folders; resuming a transfer; a size limit Noah picks; the device's folder per Mac.

## 9. Tests

- `Tests/checks/folder-sync` (pure, mutants): the planner on every case (new on either side, changed on either,
  both changed, both changed alike, deleted on one side unchanged or changed on the other, both deleted, renamed on
  either side, a rename onto a name the other side has, case twins, a folder made anew, limits, a hostile listing),
  its properties on 20,000 random three-way states (never a step on an invalid name, never a removal of a file
  changed since the index, never two files onto one name, every conflict keeps both contents, the index only on
  agreement, a second round after a perfect first is empty); the wire's ops and fields, additive; the words; and
  SyncDisk on a scratch folder (links, folders, hidden files, a file changed under a step, a move into place).
- `Scripts/files-check/live.py OUT sync`: a headless test host and the test client on loopback put two folders in
  sync, then with files changed, added, renamed and deleted on both sides between runs (the host restarted between
  them, so the index on disk is what carries), both changed (both kept), and a hostile device (names with `..`, `/`,
  a NUL, a link planted in the Mac's folder, a sync offer the plan never asked for): nothing outside the folders.

## 10. Noah's try (the device half needs his iPhone or iPad)

Steps in the pull request's description: turn both switches on, put a file in each side, change one on both,
delete one; what he should see, and what a failure looks like.

## 11. Folders inside it (sync-folders, 2026-12-20)

Noah, 2026-12-20: "Work on these: Folders inside the Sill Folder." Until this, only the top level synced. Built on
`files-sync` as its own draft (branch `sync-folders`, step file `docs/steps/2026-12-20-sync-folders.md`).

**What a person sees.** Folders inside the Sill Folder sync like its files: a folder made on one side is made on the
other (an empty one too), a file in it goes across into it, a folder renamed or moved on one side is renamed or moved
on the other, and a folder deleted on one side goes to the Trash on the Mac (or Removed from Sill Folder on the device)
with everything it held, as files do. Nothing is deleted for good, with one exception that loses nothing: a folder a
rename emptied (all it held moved elsewhere this round) is deleted when it is empty.

**Limits, and why.**

| Limit | Number | Why |
|---|---|---|
| How deep | folders **8** deep, a file in the 8th (a path of 9 parts) | deep enough for real project folders; each level is a folder opened on the way to every item, so it is bounded |
| A path | **400** bytes of UTF-8 | 1,000 items with paths that long still fit one listing (`FileTransfer.maxPayload`, 512 KiB), every `/` escaped |
| Items a side | **1,000** files and folders together (was 1,000 files) | the listing's size; more, and nothing syncs until there are fewer (which items are listed would shift with each new one, and an item missing from a listing would read as deleted) |
| Folders a side | **250** of those items | a peer's listing can make at most this many folders on the other side, and `SyncDisk.make` makes none past it, so a hostile list cannot make thousands; a quarter of the items |
| A file | 2 GB, as before | |

**Left out, and why** (each counted in the line under the device's switch; hidden ones not counted):
- Links (symbolic links) and Finder aliases: never followed, never read, never created. An alias is a regular file to
  the system, so it is known by its bytes (a bookmark: "book", 4 bytes, "mark"), the same on both sides; a received
  file with those bytes is never placed.
- Packages: a folder whose name ends in an extension of ASCII letters and digits with a letter (`Pages.app`,
  `Photos Library.photoslibrary`, `Notes.rtfd`), with all it holds. A package is one document to a person, and half
  of one synced is a broken document; the same rule by name on both sides, because the device cannot know what the
  Mac's apps call a package. A plain folder whose name has such an ending ("Notes.old") is left out too: leaving out is
  the safe side, and the line says so.
- Hidden files and folders (a name that starts with a dot): never the person's to sync (`.DS_Store`, `.git`), and the
  folder's own token and staging live there. A folder removed whole takes its hidden files with it, as Finder does.
- A folder more than 8 deep, with all it holds; a name Sill would have to change; names that differ only by case or
  Unicode form (§6: the first in UTF-8 order syncs, the other is left out with all it holds).

**A device or a Mac before folders.** The wire's `sync` value becomes 2 in this build's hello and window list
(docs/COMPATIBILITY.md). A round has folders only when the device's hello said 2 and its listing says `depth` 9, which it
does only to a Mac whose list says 2. Every other round is the top level alone, exactly as §5: a device before folders is
never sent a path or a folder step, and this device lists its top level alone for a Mac before folders. What the index
agreed on inside folders is forgotten by a round of the top level (both sides list nothing there), so going back and
forth between generations never removes anything: a file on one side only comes back.

**How the planner reads trees.** The same three-way comparison (§4), item by item by key (each part's NFC, lower case),
parents before what they hold. A folder is an item with a mark in the index instead of a SHA-256. Added to §3:
- A folder new on one side is made on the other; every folder a file, a rename or a conflict's copy lands in is made
  first, parents first, in the receiving side's own names (a folder whose case differs between the sides keeps each
  side's).
- A folder deleted on one side is removed whole on the other only if everything it holds there is as both last agreed
  and it holds nothing left out or held back; the step names a digest of what it holds (each item's path, SHA-256 or
  folder mark), and the side doing it reads the folder again and does it only if the digest is the same. Otherwise what
  is unchanged in it is removed one by one and the rest comes back, its folder made again.
- A folder gone from one side whose other copy is whole as agreed, and a new folder there that holds the same (by
  relative key and SHA-256), is one rename of the folder: a rename or a move. Else files are matched one by one (§4),
  across folders too, and a folder its files all left is pruned.
- A name that is a file on one side and a folder on the other is left alone on both, with all under it, and counted.
- The device's steps go in one message: what does not fit waits for the next round, its sends first (each with its
  pull), so a step's folder is always made before it.

**Threat list (a hostile peer, or a race on the disk), and the check case for each** (`Tests/checks/folder-sync`, the
loopback gate `live.py OUT syncdeep`):

| # | Threat | What stops it | Checked by |
|---|---|---|---|
| T1 | A path that climbs out: `..`, `a/../b`, `./a` | every part must be a name `SyncNames.valid` takes (no dot first, so never `.` or `..`) | "not a path the folder takes"; the hostile tree; `apply` on a hostile path; gate hostile listing and offer |
| T2 | An absolute path, an empty part (`/a`, `a/`, `a//b`), a NUL, a `:` | the same: an empty part is no name, `/` splits parts, NUL and `:` are never in a name | the same cases |
| T3 | A separator smuggled in a name: a slash look-alike (`∕`, `／`) or a combining mark right after `/` | only U+002F splits, by scalars; a look-alike is a character of one part; a part may start with a mark and stays its own | "a slash look-alike is a character of one part", "cut at the "/" before it" |
| T4 | A path too long or too deep | 400 bytes, 9 parts; a folder 8 | the 10-part, 401-byte, 9-deep-folder cases; the disk's "never 9 deep" |
| T5 | A step or a write through a link: a folder in the folder that is a link to elsewhere, or one swapped for a link after the listing | every step reaches its item through the folders on its way, each opened `O_DIRECTORY | O_NOFOLLOW` from the folder's own, and acts from there (`openat`, `mkdirat`, `renameatx_np`) | "never through a link" for make, rename, place and open; "a folder swapped for a link: nothing through it read, moved, removed or written"; gate: the Mac's link named as a device folder |
| T6 | A link read or followed by the listing | `lstat` (Mac) or FileManager's attributes (device) never follow; a link is left out; the listing descends only into what a look saw as a folder | "a link's target never read"; gate "no link followed" |
| T7 | A link or an alias created | no step makes a link; a received alias is never placed | "a received alias never placed" |
| T8 | A removal of something the person changed meanwhile, or of a folder holding something left out | a file's removal names its SHA-256, a folder's its digest, read again before; never a folder that holds something left out | "a folder that changed since: not removed", "a folder holding an alias: never removed whole", the random trees |
| T9 | Thousands of folders made by a hostile list | 250 folders a listing, `SyncDisk.make` none past 250 on its side | "300 folders: 250 made"; "folders made up to 250 in all, none past"; gate 300 folders |
| T10 | Two names of one key overwriting each other (case or Unicode form, Mac vs device) | one key per item; a twin is left out with all it holds; a move into place never replaces what it did not see (RENAME_EXCL) | the case and NFD twins cases |
| T11 | An offer of a file the plan never asked for, or into a folder it never named | the Mac takes a device's sync offer only by name, size and SHA-256 of the round's pulls; the device only valid paths at its listing's depth | gate offers 77 and 79; `deviceTakes` at depth |
| T12 | A rename into itself, or onto something | `to` never inside `name`, nothing at `to` | "never into itself", "never onto a file" |
| T13 | A package or hidden folder made | `make` refuses a package's name and a hidden part | "never a package"; gate "no package or hidden folder made" |
| T14 | A message too big for the wire | 1,000 items of 400 bytes fit; the device's steps are cut to one message | the payload cases; "300 conflicts on long paths" |
| T15 | A path sent to a peer before folders | a round has folders only when both said 2 | `roundDepth`; gate run 4 against a Mac that says 1, and the `sync` gate with a client before folders |

**Not done here.** A folder the Mac's person chooses (§8); renames of a folder whose files also changed are files
moved one by one (correct, just more steps); a folder renamed only in case is not renamed on the other side (as a file,
§6); a folder that holds something left out is never removed whole, so after the other side deleted it, the synced
files in it go and the folder stays with what was left out.

## 12. A notice for each sync event (files-followups, 2026-12-22)

Noah, 2026-12-22: "When a sync event happens, show a notification on the screen like you do when paste or a file transfer
happens (i.e. Sync deleted X folder/document, Sync added a.txt to Sill/Sill Folder/Test/)".

`Sources/StreamProtocol/SyncNotices.swift` has all of it, pure: what a round did as events, the words, and the board that
says which notice shows when. `DeviceFiles` says what happened as it happens, `StreamClient+Files` keeps the board by the
monotonic clock, `FileChip` draws its notice in the transfers' own corner and form, with a sync's arrows.

- **What is said**: added, updated, renamed, moved, deleted, both versions kept (and this device's new name), not enough
  room, not saved, stalled, and a folder that cannot sync at all. With the name, and where: "Added “a.txt” to Sill Folder ›
  Test.", "Deleted the folder “Test” from the Sill Folder." A folder and what is in it are one thing.
- **What is not**: a person's own transfer that went first, the session's end, a lock, a switch, a file that changed while
  it was read: the next round makes those good.
- **Volume**: a burst is gathered until nothing more came for 2 s (10 s at most) and until its files are here, and is one
  notice: "Added 400 items to the Sill Folder.", or with several kinds "Sill Folder: 3 added, 1 updated, 2 deleted." Files
  that take a while show one line with a percentage (after 1.5 s, and only if as much again is left) and a way to hide it.
  A document that saves itself is said once a minute at most, the same fault once in ten.
- **How long**: a change 5 s, a fault or a conflict 8 s, counted only while it is on the screen. What nobody could see waits:
  a change 5 minutes, a fault or a conflict until it is seen. A transfer, a Paste's note and a recording's go first.
- **The switches**, in the device's Settings under Sync the Sill Folder while that is on: **Show Sync Notices**, on; under it
  **Include This iPhone’s Changes**, off: a line too when a change made on this device has reached the Mac. Both are the
  device's own preference and never sent.
- **The wire**: `syncPlan`'s optional `did`, the steps the Mac did itself, for the second switch. Left out when it would not
  fit in the message with the plan. An older device reads none; an older Mac sends none, and then only this device's files
  the Mac kept are said. Paths in it are held to what the folder takes, as every path from the other side.
- **Checks**: `Tests/checks/sync-notices` (words, the board, 3,000 random sessions, mutants); the device's own code against
  the Mac's own hub over loopback in `Tests/checks/device-files`; photos by `Scripts/harness-photos/sync-notices-duo.cases`.
- **The Mac** says nothing of a sync in its menu yet: a question for Noah.
