**The docs say what was submitted for 0.8.0 (2026-12-30, branch `docs-as-submitted-080` from main at 68619031d).** Docs only.

0.8.0 (4677) was submitted for App Review on 2026-12-29. Two texts were changed on the way in, and TestFlight's What to Test on
2026-12-30, so docs/app-store-metadata.md no longer said what Apple has. It does now, block for block, compared with what App Store
Connect returned on 2026-12-30.

- **What's New:** the first line is "Hello! I am really excited to share this update. It’s a big one!" (it went on "so here’s what I’d try
  first."), and a Tip Jar paragraph follows it, the first of the list (Noah, 2026-12-28). The rest was the same.
- **The review notes:** `{MAC-DOWNLOAD}` is the nightly's page, with "(the .dmg there; Developer ID, notarized; public on release day)",
  since Sill for Mac 0.8.0 is tagged on release day (Noah, 2026-12-29). The rest was the same.
- **Description, keywords, promotional text:** the same to the letter.
- **What to Test** has a section of its own now, for the first time: 0.8.0 (4677)'s, with the paragraph on picking a window.
- **Around the blocks:** the version's and the build's rows, the lengths, where the reviewer gets Sill for Mac, and "If a part isn't in the
  build" (without the Tip Jar, What's New loses its paragraph too).
- **site/privacy.html:** "Last updated December 29, 2026", as the published page says. The two pages are the same file now.

Noah, 2026-12-30: 0.8.0 stays as submitted, so "One thing works differently" stays too, and Bring Windows to the Desktop is on for everyone in
it. #832 (on for new people only) is not part of 0.8.0; it changes the same paragraph, and whichever of the two is merged second has to
settle it: these blocks are 0.8.0's record.

Merging this makes main's commit count grow, so the next nightly replaces the one the reviewer is pointed to, with the same app.
