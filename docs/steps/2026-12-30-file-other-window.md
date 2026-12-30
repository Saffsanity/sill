**A file on its way from the Mac is kept when another window of Sill receives one (2026-12-30, branch `file-other-window` from main at 6861903).**
Found by reading, not reported by anybody. It takes two windows of Sill (an iPad, an iPhone Duo), one of which may be out of sight.

**The cause.** `DeviceFiles` emptied the staging folder as each transfer from the Mac began (`incomingOffer`, `syncOffered`), on the
ground that "no transfer runs: one at a time". One at a time is one `DeviceFiles`, and each window has its own; the folder,
`SillDocuments.incoming`, is every window's. So a second window's file, or its Sill Folder's sync with nobody touching anything, unlinked the first
one's half-written file. That one went on to 100% into a file with no name, and the move into From ‹Mac› failed: "couldn't save", and
the rest of that transfer stopped.

**What it does now.** Only the launch empties the folder (`cleanIncoming`, as before). Every end of a transfer already deletes its own
file; the one that did not, a transfer let go with its window, does now (`DeviceInbox.Part`'s deinit). Two transfers never share a name:
the Mac's transfer number is random and in it, and a name that exists is refused (`O_EXCL`), as before.

**Verified.** `device-files`: 197 checks, with two new scenes: two windows and a third's Sill Folder on one staging folder, over loopback against the Mac's
real `FileHub`. The two scenes alone, with main's `DeviceFiles.swift`: 5 of 17 checks fail, the
first window's file ending in `cantSave`; with this one 17 of 17.
**Not verified.** Nothing ran on a device. To try: two windows of Sill on an iPad, each with a Mac; a video of some hundred MB to one, a small file to
the other while it runs.
