**The Apps list: Favorites, and a sort that is remembered (2026-12-23, branch `apps-favorites` from `test-build-071-fixes-2` at 85acd38be).**

Noah, 2026-12-23: "let's add the ability to show favorites below Open Now but before All apps in the Apps button list, and also the
ability to sort it different ways after opening it (last updated, last used, A-Z, Z-A, etc), and using the filter last selected for
the next use". He then said to iterate without him, so each choice below is a suggestion he can still change; the mockups of the
alternatives are in the handoff's `next/aa-and-apps/mockups/`.

- **Favorites**: this device's own, a list for each Mac (`FavoriteApps`, by the Mac's identity, by its name while not paired), in the
  order the person gives them. Never sent, so they work with every Sill for Mac. Kept through a pairing, forgotten with the Mac.
  Hold an app: Add to Favorites; a favorite: Move Up, Move Down, Remove from Favorites. Several at once: Edit Favorites, a star on
  every row, the button beside the search box reading Done; the rows keep their places until Done.
- **Each app once**: an open favorite is in Open now with a small star and back in Favorites when it closes.
- **The button** beside the search box: Sort All Apps By A to Z, Z to A, Last Used, Last Updated; Show Favorites (on); Edit Favorites.
  The sort is All apps' alone and remembered on the device for every Mac; its name stands beside All apps unless it is A to Z.
- **Last Used**: when the app was last in front on the Mac. macOS's own date (Spotlight's) existed for 17 of 120 apps here, so Sill.app
  also notes the time as an app comes to the front or leaves it (`AppUseRecord`: the newest time of each app, on the Mac alone, in its
  defaults, written every 5 minutes at most; no timer). It fills in from the update on.
- **Last Updated**: the change time of the app's Info.plist, which an install or an update sets. Tried and left: its modification
  date (its maker's build day; 1979 for one app) and Spotlight's date added (yesterday for nearly all, unchanged ones too). macOS's
  own apps, all dated by macOS's last update, come after the others. A Mac set up from another Mac's data has that day for all.
- An app without a date is last, A to Z, with no words at its right.
- **Battery**: kind 63 (`AppDates`), asked only while the list is open and sorted by that date, and again as an app opens or closes
  meanwhile; an answer is used again for 2 s. Reading 120 apps took about 0.1 s for Last Used, 4 ms for Last Updated.
- **An older Mac**: both sorts by date dimmed, "Update Sill on ‹Mac›" under them; the list A to Z, the choice kept for other Macs.
- The first order by date in a session: All apps' rows wait for the Mac's answer, a second at most, so none moves under a finger.
- **Off console** (another user's Mac on view): no button and no favorites, as nothing is opened from there.
- **Checks**: `apps-list` and `app-dates` (new); `compatibility`, `protocol`, `mac-trust`, `lock-policy`, `pointer-control`.
  Gate: `Scripts/app-dates-check/run.sh`. Photos: `Scripts/harness-photos/apps-favorites-duo.cases`.
- **For Noah to try**: holding an app (a photo cannot), and Last Used over a day of use.
