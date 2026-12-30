**The Apps list opens sooner and types smoother on a Mac with many apps (2026-12-30, branch `apps-list-quick` from main at 6861903).**
The list made a row, with its icon, words, button and menu, for every app of the Mac before it showed any: about 120. And at each draw (each letter
typed, each piece of news from the Mac while it was open) it sorted them all and, sorted by a date, made a `DateFormatter` for each row.

- The rows are in a `LazyVStack`: those in view are made, the others as they are scrolled to.
- `AppsList.Kept` sorts again only when the apps, the open ones, the favorites, the sort or the dates changed.
- One formatter for each form of a date, made anew for another calendar or time zone.

Measured on this M2 Pro while other work ran, optimized, not in the app: a list of 120 rows like these, in a window never shown, made and laid out in 63 ms, lazily in
10. One sort 0.4 ms. 120 formatters 25 ms at each draw, one for all 0.05. An iPhone is slower than this Mac; nothing was measured there.

The list's own box, which stops every animation in it (Noah, 2026-12-20), is around the lazy stack as it was around the plain one: rows come without motion.

Not looked at: a photo or a device. What to look at: the list opening in its box without rows that fly in, scrolling it fast, VoiceOver through it.
Battery: less work when it opens and while typing; nothing at rest, where the list is closed.
