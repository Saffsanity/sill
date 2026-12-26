**Two Sill windows on one iPad no longer lose a Mac that was just paired (2026-12-26, branch `saved-macs` from main at 8ac07f8).**

Found by a review of the widgets' branches, which had the same fault in their own file: each window of Sill (a StreamClient)
read the lists this device keeps once, as it opened, and stored the whole list from its own copy. With two windows open, a Mac
paired in one was not in the other's copy, so the other's next write (it connected, took its Mac's addresses, saw a home door
speak TLS) took it out of the stored list. The same write pruned what belonged to that Mac by the older copy: its group, its
name, its kept picture and its kept password for the lock screen. A Mac forgotten in one window came back the same way.

The mend: `StoredList` (iOSClient/StoredList.swift, pure), one per list, which every window joins as it opens and stores
through (`SavedLists`, StreamClient+Remote). A store writes, then gives the list to every other window before it returns. All of
it is on the main thread, so no window's copy is ever older than what is stored, and the rules that change the lists, and the
14 places that call them, stay as they were. Chosen over reading the store again before each change (every one of those places
would have to remember to) and over merging at the write (a removal and a Mac the copy never had look alike without a third copy).

Every list the app keeps, and whether another window's write could take from it:
- Saved Macs (`Sill.savedMacs`; the pairing record is this one: pin, key, addresses, revoked): not safe, mended.
- Groups (`Sill.macGroups`), this device's names for its Macs (`Sill.macNicknames`), favorite apps (`Sill.favoriteApps`), Macs
  with Direct Wireless (`Sill.directWirelessMacs`): not safe, mended the same way.
- A Mac's window order (`Sill.windowOrder.…`, a key for each Mac): safe between two Macs; two windows with the same Mac each
  stored their own order. Mended: the order goes to the other windows with that Mac as it is stored.
- The tour's steps (`Sill.tourSeen`, `Sill.tourSkipped`): not safe (a card passed in one window could come back). Mended: a
  save joins what is stored (`TourMemory.joining`), as a memory only grows.
- Kept pictures (a file for each Mac) and passwords (a Keychain item for each Mac): each safe by itself, but pruned by the
  saved Macs' copy, so mended with it.
- Safe already: the device key (one Keychain item, read each time), the keyboard's remembered heights (one object for the app),
  the clipboard's last count and the last connection test (one value each, the newest is right), the screen's learned rate (a
  key for each screen), the Sill Folder (the device keeps its files and no list; the Mac keeps what was agreed), every switch and choice in Settings (one key each, read as it is used).

What changes on screen: with two windows open, a Mac paired, renamed, grouped or forgotten in one shows so in the other at once
(before: at that window's next opening). A window waiting to reconnect to a Mac forgotten in the other stops waiting.

Stored keys and forms are as they were: the released app and an older build read them. Nothing on the wire.

Verified: the proof first, `Tests/checks/stored-list` with main's way of storing modelled beside the new one: the paired Mac is
gone after the other window's first write, and 2,000 random lives of up to four windows lose something main's way and nothing
now. Its counts and the mutants' are in the pull request.

Not verified: two real windows on an iPad (Noah's step). The harness opens one window.

Merging: `widgets-groundwork` (#697) adds two lines after the favorites' store in AppsSortButton.swift and one in
`storeSavedMacs`; keep both sides. Its shelf reads the stored lists, which stay right.
