**The key row's check catches the two faults it missed (2026-12-26, branch `row-typing-latch` from main at 8ac07f8).**
Two of the 20 mutants of `Tests/checks/row-typing` passed its 38 cases on main. The code was right in both places; the
cases were missing, and `iOSClient/RowTyping.swift` is unchanged.
- "keys with no shift latched": a digit, a mark or a space typed with nothing latched on the row would have gone as a US
  key instead of text, so the 1 would be & on a French Mac. No case typed a digit with nothing latched. Now one does.
- "a tapped shift never spent within an edit": one edit can reach the Mac in pieces (`InputOverlayView.typedActions`: a
  dictated line break's lines, a correction), with one `RowTyping.Capitals` for all of it, and shift tapped once would have
  capitalized each piece. The check's model typed every edit in one piece. It has `edits` now: a tapped shift takes the
  first letter of the first piece that has one, a piece of spaces does not spend it, and a locked shift takes every letter.

**Verified (2026-12-26).** 42 of 42 cases; both mutants caught (1 and 2 cases fail). The other 18 were caught before
and only cases were added, so they were not run again.
