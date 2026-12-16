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
a file deleted on one side goes to the Mac's Trash, or on the device to Files › Sill › Removed from Sill Folder.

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
| 4 | Size limit, what is left out | Files up to **2 GB** each, **1,000** files a side; left out: hidden files (a name starting with a dot), folders (so packages, and subfolders in this try), links (never followed), names Sill would have to change to keep (`/`, `:`, invisible characters), and what is over the limits. What is left out is counted and said | a first try kept flat and small |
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
- **Rounds.** The device lists when a session starts (and the Mac's list says `sync` 1), when the Mac asks
  (`syncAsk`: its folder changed, or a round's transfers ended), when its own folder changed (looked at every 5 s
  while connected), and once a minute. One round at a time for each device; a round whose plan is the same as the
  last two in a row asks for no next round (a file that cannot be read never loops).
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

Subfolders; a folder the Mac's person chooses (and its permission row); the menu's line for the folder; a status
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
