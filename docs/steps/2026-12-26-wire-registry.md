**The wire's registry: one checked file that lists every kind number, field, enum case, generation and stored key with its owner (2026-12-26, branch `wire-registry` from main at 8ac07f8).**
Noah's next release is put together from about eighty drafts written apart, each of which chose its own kind numbers, hello fields
and stored keys. A review across all of them (sill-handoff's `next/review-wire/`) found no two of his own drafts taking one number or
name, but only by reading 161 pull requests; and it found that the claims lived in three places, none of them checked: the comment
list of held numbers in StreamMessage.swift (which said "59 free" while two comments in the same file said 59 is held), a file of the
handoff outside the repository, and docs/COMPATIBILITY.md's prose. Community pull requests written against older mains do clash with
what shipped (kind 45, 48, 49 and 51; the window list's `desktopDisplay`), and nothing would have said so had one been merged.
- What: `Tests/checks/wire-registry/registry.tsv`, 819 lines read from the source by the check's own reader: main's 50 kinds, the 19
  numbers held for work named there and the 5 kept for the checks' mutants, 477 fields of the 80 Codable types in
  Sources/StreamProtocol, 45 cases of the 9 enums a peer decodes, 29 generation numbers, 76 keys Sill for iPhone and iPad keeps in
  UserDefaults and 75 of Sill for Mac; each with the release it first shipped in (read from the tags v0.3.0 to v0.7.0), and for a
  kind after the first public build who is sent it. And 45 lines `claimed` by the open drafts (kind 66 and `pqIdentity`, #666;
  `keyLegends`, #597; `unchosen` and `firstSetup`, #726; `sharpIcons`, #710; MacInfo's `kind`, #702; PadList's `combined` and
  `parts`, #675; each draft's new stored keys), so that those drafts pass as they land, whichever lands first.
- `check.py` reads the source as text (no compiler: 3 s) and fails: a kind, field, case, number or stored key in the source without
  its line (so the second taker of a number, who cannot have that line too, fails on its own pull request); two lines for one number
  or name; a held number made a case; a kind renamed or renumbered; a field retyped or renamed; a required field added to a message
  that shipped; a case added to an enum a peer decodes without the field that gates it; a kind after the first public build that
  does not say who is sent it; a generation raised in the source alone; a stored key dropped or renamed; and anything that was on
  main and is gone (its line then says `never`). Its reader proves itself first on samples, so a layout of Swift it cannot read fails
  the check instead of passing it.
- Decisions taken, for Noah to confirm: 59 is written as held for #558 (Trackpad Only), as the two comments and the handoff said,
  not free as the list said; the list in StreamMessage.swift stays, for the reader, and says where the checked one is. `claimed`
  lines stay `claimed` after their draft merges until somebody writes `main`: the check takes both.
- Not in it yet: files, Keychain items, the saved records' fields (SavedMac, the Mac's trust list), words inside a string field
  (kind 49's `op`, a reason), bytes inside a binary payload, launch arguments that are only read (`-Sill…`). The reader lists a
  few `"Sill.x"` names that are no stored keys (a queue's label, the update's file names); they have their lines all the same.
- Verified: the check passes on this branch (819 lines against 50 kinds, 477 fields, 45 cases, 29 numbers, 76 keys, 75 Mac keys);
  25 of 25 mutants caught; the whole assembled test tree of 2026-12-26 (test-all-1226b, about eighty drafts merged) judged against
  this registry: 0 disagreements, which is also the proof that the drafts' claims do not collide. `repo-rules` passes.
- Not verified: every pure check, left to GitHub's run on this head (comments alone changed in StreamMessage.swift; no mutant's
  pattern names the two comment lines that changed: grepped).
- For the drafts that add something after this lands: `Tests/checks/wire-registry/run.sh --lines` prints the lines to add.
