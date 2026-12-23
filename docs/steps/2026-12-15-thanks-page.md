**A thank-you page in both apps: the sponsors and the contributors, built in (2026-12-15, branch `thanks-page` from main at 43765e5).**
Issue #154 asks for an area in the app acknowledging all supporters and contributors; Noah put it on the 0.8.0 list
(2026-12-15).
- What: Sill for iPhone and iPad, Settings, a Sponsors and Contributors row over the version (after App Icon), opens a
  sheet, "Thank You": the public sponsors by the name they show on GitHub, "And sixteen more who sponsor privately.",
  then each contributor with what they brought; every name opens the person's GitHub page in the browser. Sill for
  Mac, Settings › General, a Sponsors and Contributors… button above Quit Sill opens the same page as a sheet.
- The list: `Sources/SillMenuBar/Thanks.swift`, one Swift file, Foundation only, compiled into Sill for Mac (its own
  folder) and into the iOS app (the project names `../Sources/SillMenuBar/Thanks.swift`, as it does the icons under
  Packaging). Built in, never fetched: no server, no tracking. The site's page is `site/contribute.html`;
  `Tests/checks/thanks` reads the page and fails while it and Thanks.swift differ (a name, an account, the order, the
  private count, the month, a contribution's words or pull request), naming the first difference. Thanks.swift was
  made from the page as it is on main (29 public sponsors, 16 private, 21 contributors, 47 contributions).
- Refresh: docs/release-checklist.md, part 2, a new item in the release's pull request before either app is built:
  both files together, then `Tests/checks/run-all.sh thanks`. The old item after the release now points to it.
- Not in the apps: the site's two people who built on Sill in pull requests that aren't part of it, the issue
  openers' sentence, and every tip link (docs/LAYOUT.md: tip links never in the iOS app). Contributions show as text
  under the name, without their pull request links (the brief: names open the person's GitHub page).
- Words (Thanks.Copy, checked): the row "Sponsors and Contributors", its footnote "Thank you to everyone who
  sponsors Sill or has added to its code."; the page "Thank You", "Sill is free and open source. These people help
  make it.", the headers Sponsors and Contributors, the footnotes "As of December 2026. Sponsors who make their
  sponsorship public on GitHub are listed by the name they show there." and "Code in Sill that came from other
  people. Each name opens the person’s GitHub page."
- Photos: `-SillSettings 1 -SillSettingsScroll thanks` (the row), `-SillThanks 1` (the page, DEBUG only); the Mac's
  sheet in `-SillRenderPreviews` as thanks-light.png and thanks-dark.png.
- 2026-12-22: Noah is first among the contributors in both apps, with one line, "Creator and maintainer of Sill" (his
  word of 2026-12-21; until now only in the 0.7.1 test tree, a0f7b01b, #575). `Thanks.maker`, apart from
  `contributors`, which stays what the site's page lists: the site has no line for him. The contributors' footnote is
  now "Sill’s maker first, then code that came from other people. Each name opens the person’s GitHub page." The check
  has three cases more and three mutants (W3 to W5). `-SillThanks 2` opens the page at that row (DEBUG only).
