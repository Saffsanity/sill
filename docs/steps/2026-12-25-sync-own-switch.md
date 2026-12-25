**Share files with devices turned off no longer stops the Sill Folder's transfers, and nothing half written stays in the Sill Folder (2026-12-25, branch `sync-own-switch` from main at 91f081a).**

Two faults of one cause, found by the review of the Mac app of 2026-12-21 (host findings 6 and 7) and still in main:
FileHub carries two kinds of transfers, a person's and the Sill Folder's, and two of its rules knew only the first.

- With Share files with devices off and the Sill Folder's switch on, any change in what the coordinator tells the hub (a
  device joined or left, a name came, a link's reading) stopped every transfer, the Sill Folder's too. The device listed
  again about 10 s later and each unfinished file began again, so a large one might never arrive. Each switch now stops
  its own transfers alone (`FileHub.update`).
- What a crash or a forced quit left half written was deleted from the Share files folder alone. The part of a Sill Folder
  file stayed for good in the hidden `~/Sill Folder/.Sill Incoming`, up to 2 GB each time. `cleanOnce` now runs before the
  Sill Folder's first file of a launch too, and a quit cleans every folder this launch took files into. As before, no
  folder is looked into before a file comes for it.

A session that is gone or no longer paired is now judged before the switch, so its transfers end as `lost` or `notPaired`
even with Share files off (they said `off`).

Verified: `file-hub` (three new parts: the Sill Folder's two transfers through another device's joining and leaving with
Share files off, the file whole; its own switch and Share files' each stopping its own; a crash's leftover deleted before
the first file, not again, and a quit leaving nothing).
Not verified: the new mutants (listed, patterns found once each; heavy work waited for Noah's test), a real device.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; the loopback gates `sync` (24 of 24) and
`syncdeep` (25 of 25). The eight new mutants of `file-hub`: seven caught, one missed (the leftovers deleted at every offer:
the second offer of the check was refused before the folder was looked at). A second device's file taken beside the first's
catches it: 142 checks, 8 of 8.
