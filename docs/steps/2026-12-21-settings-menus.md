**Settings as four everyday rows and eleven menus; Noah first among the contributors (2026-12-21, branch `settings-menus` from `test-build-071` at 3f35513).**

Noah, 2026-12-21: "there are way too many settings in the app. Is there anyway we could add a menu inside of settings
except for the key settings that need to be toggled constantly like frame rate, link speed, resolution, and full screen
mode?" Of the second mockup (handoff duo/mock/settings-menus-mock-v2.png): "full screen should not be a drop-down box but
a button", then "settings looks good go for it". Of the thank-you page: "please add me to the top of the list of
contributors", then "can you just write 'creator and maintainer of Sill'".

What it does (docs/settings-pane-plan.md, "Menus", says it all):
- Settings' first screen: the header as before, the callouts, Quality, Resolution and Frame Rate in one card with its
  footnotes, the Full Screen button and its footnote, "More Settings" and a card of eleven menus (name, a one-line
  summary, a chevron), the version, Disconnect. Each menu opens a page inside the pane, "‹ Settings" back, the page's
  name as its title, Done closing Settings from anywhere; every row on its page as it was.
- `iOSClient/SettingsMenus.swift` (pure, pbxproj A5ED/F5ED) says which group of rows is on which page, the order, which
  menus show here, the summaries, the two parts of a screen around the Duo's fold, and where each harness key opens.
  `Tests/checks/settings-menus` holds it (every row on exactly one page, the first screen's four, the order rules, the
  menus on each device, the summaries word for word, every key) and the panel's text to it, with 40 mutants.
- HostSettingsPanel: `macPart`, `devicePart` and `thisDevice1…8` became one getter per group of rows, each drawn behind
  its own `AnyView` (`rowView`): no view's type grows with the rows (the iOS 27.3 crash: docs/steps/2026-12-20-build-b.md),
  and the 16 MB main-thread stack stays (the check reads the project). The rows' code is unchanged but for the scroll
  ids, which are the rows' now (`-SillSettingsScroll` opens the row's page; `-SillSettingsPage` new).
- Back: "‹ Settings", ⌘[, VoiceOver's escape on a page, and a swipe in from the leading edge (`SettingsBackSwipe`, a pan on
  the window beside every other recognizer: full screen's `EdgeSwipe` judges its start, `EdgeReveal` its finish).
- Thanks: `Thanks.maker` (Noah Saffer, Saffsanity) first among Contributors on the device's page and Sill for Mac's
  sheet, "Creator and maintainer of Sill" under it; the footnote "Sill’s maker first, then code that came from other
  people. Each name opens the person’s GitHub page." He is not in `Thanks.contributors`, which the site's page lists:
  the site (another repository) would need an `<li>` for him first in its Contributors and the new footnote to show
  the same; the `thanks` check compares only the others with it, and checks his row and words.

Where a row the brief did not name went: Name (This iPad's name) to Connection and Security, after Away from home (the
Macs a device paired list it by it); Bring Windows to the Desktop to Picture and Display, under the Virtual Desktop after
"Applies to every device…"; Hold to Show Window Controls to Touch and Trackpad; "SillHost keeps these until it quits."
after Direct Wireless; the encoder's, a refused change's and the link's callouts over the first screen's card (a refused
change's also over each page's Mac rows).

Left as it was: `FullScreenPolicy.rowsPlace` is no longer read (Full Screen is always on the first screen); its check
still holds it.

The tour's Settings card followed (2026-12-21, on resuming): its subtitle "‹Mac›’s settings, then this ‹device›’s." became
"Everyday settings, then menus.", and "Take the Tour and What’s New are there too." became "… are in About
and Help.", since they left the first screen (TourPolicy, the tour check and its two mutants of those lines, the walkthrough
plan's table). The tour's mutant "darkening's room given to set B" finds no pattern on test-build-071 already (before
this branch): not this branch's.

Verified: the iOS sources typecheck for the simulator with and without DEBUG (swiftc -typecheck, no DerivedData);
settings-menus, thanks, settings-pane, tour, dictation-record, thumbnail-hold, duo, repo-rules and full-screen pass;
settings-menus' 40 mutants and thanks' 34 caught. Not verified here, and why: see the pull request.

Resumed 2026-12-21 04:00, after Noah's pause: the photos (Scripts/harness-photos/settings-menus-duo.cases) showed a page
of this device's rows alone in the book pose all on one page with the other empty; such a page is now split in two
around the fold, its first half leading (SettingsMenus.Content.aroundFold, the check and mutants D8, D8b, D8c). The
thank-you page takes `-SillThanks 2` (DEBUG): opened at the Contributors, Noah first, for a photo.
