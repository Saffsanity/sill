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



Resumed 2026-12-21 04:00, after Noah's pause: the photos (Scripts/harness-photos/settings-menus-duo.cases) showed a page
of this device's rows alone in the book pose all on one page with the other empty; such a page is now split in two
around the fold, its first half leading (SettingsMenus.Content.aroundFold, the check and mutants D8, D8b, D8c). The
thank-you page takes `-SillThanks 2` (DEBUG): opened at the Contributors, Noah first, for a photo.

Verified (2026-12-21, this Mac, Xcode 27.1): settings-menus (352 checks), thanks (48), settings-pane (431), tour
(1,097,640), dictation-record, thumbnail-hold, duo (465,883), repo-rules (13 of 13) and full-screen pass;
settings-menus' 42 mutants and thanks' 34 caught, and the tour's two changed mutants (its other 171 patterns still found
but "darkening's room given to set B", missing on test-build-071 already); `swift build -c release`; xcodebuild of the
iOS app for the simulator, Debug and Release, both BUILD SUCCEEDED with LC_MAIN stacksize 16777216; the iOS sources
typecheck with and without DEBUG after the last model change. Harness photos on the agents' Duo (iOS 27.1), 36 cases of
`settings-menus-duo.cases` (handoff next/settings-menus/photos/run/525f789614e6) and a probe against test-build-071
(photos/probe): the first screen and every page open flat, on the cover, in the book and laptop poses, large type, right
to left, the thank-you page at Noah's row. Sill for Mac's sheet from the bare SillMenuBar's `-SillRenderPreviews`
(thanks-dark.png, thanks-light.png): Noah first, "Creator and maintainer of Sill".

Known, not this branch's: on the cover upright, the Touch and Trackpad rows' column sits about 13 pt left of the rest
(test-build-071 shows the whole cover column so whenever those rows are in it: photos/probe/3f355135de10/cover-end.png);
with the menus it is confined to that page.


## Stats for Nerds placed (2026-12-21, after test-build-071 moved to b179a9f9)

test-build-071 merged in (b2b6ddf9). HostSettingsPanel.swift conflicted in three places, each settled the menus' way:
the `-SillSettingsScroll` switch (SettingsMenus.anchor kept, `stats` added there), the row IDs (gone; `statsRowID` is
`SettingsMenus.Row.statsForNerds`), and the device's rows (on pages; Stats for Nerds' switch, `.onChange` and footnote
word for word in its own getter `statsForNerdsRow`). It is the last row of Picture and Display, this device's (under
This iPhone / This iPad), always shown, named last in the page's summary. Verified at 908ff32a: settings-menus 360
checks and 50 of 50 mutants, the touched checks and run-all in full passing, swift build -c release, iOS Debug and
Release for the simulator (16 MB stack in both); harness photos (39 cases against d64d3936: 25 identical, the rest only
where the row and the summary changed, the glass Done button's shading and a 1-count difference on one page).
