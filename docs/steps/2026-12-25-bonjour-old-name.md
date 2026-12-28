**An old Bonjour name going is not taken for the loss of the new one (2026-12-25, branch `bonjour-old-name` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (host finding 5), still in main. A Mac registered as "Kitchen (2)" (two
Sills of one name for a while) that gets "Kitchen" back, at a rename or as the service is set again after a wake, hears of
the new name's registration and then of the old one's removal. That removal cleared the new name: the menu said
"Registering on the local network…" though devices saw the Mac, and about 20 s later the listener was replaced, so the
Mac left the devices' lists for a moment or showed as Remote. Sessions went on.

`ServiceRefresh.loses`: a removal is the loss of the registration only when it names the one registered now, never a name
a rename gave up. With nothing registered a removal starts the tries as before.

Verified: `service-refresh` (the rule and its wiring in StreamServer.swift), StreamServer.swift type-checked with its module.
Not verified: the new mutants (listed, patterns found once each; heavy work waited for Noah's test); in which order macOS
sends the two, which is likely and was not seen.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; every mutant of `service-refresh`, 54 of 54.
