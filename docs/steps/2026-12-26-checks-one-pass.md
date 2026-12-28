# The checks that compile the whole wire format compile it in one pass (2026-12-26, branch `checks-one-pass`)

One CI run took 1 h 47 min on 2026-12-26 (run 51933561973), 83.5 min of it the 197 pure checks, and five runs at a time
left 28 waiting. 92 of the checks compile all of `Sources/StreamProtocol` (59 files, 13,290 lines) with their own files,
on GitHub about a minute each; that compile is nearly all of what they take.

- **What changed.** `-wmo` beside `-O` in `module.py` and in the 22 `run.sh` and `build.sh` that name `StreamProtocol/*.swift`
  themselves. Without it swiftc starts a compiler for each few files and each reads all the others again. The same
  sources, the same `-O`; what a check asks is unchanged.
- **Measured on this Mac**, other work beside it, one check after another. `names`: 46.2 s to 31.1, `row-typing` 61.6 to 34.7,
  `camera` 45.7 to 29.6. The 88 of the 92 timed both ways (the one before with laptop-keyboard's tree): 2,972 s to 2,033, a
  third less, none slower by more than 3 s. On GitHub the same 88 took 3,988 s, so about 20 of the 107 minutes should
  go. That is worked out, not measured there.
- **Checked.** All 92 and `repo-rules` pass. Mutants through both ways of compiling: `device-gate` 14 of 14, `row-typing` 18 of 20.
  Its two misses (`keys with no shift latched`, `a tapped shift never spent within an edit`) are main's: missed with the
  old compile too. The check lacks a case for each; not mended here.
- **Left for later**, each measured on the three checks above or read only:
  - `-Onone -wmo`: 46 s to 7.7. But `camera`'s run goes from 0.4 s to 28, so it is a choice check by check; two checks'
    mutants compile that way already.
  - StreamProtocol compiled once and linked to each check: the most to win, but the checks count on being one
    module with it (its `internal` and `package` names), so each would have to be gone through.
  - Only the checks a change can touch: many read other files as text (`full-rate`, `lid-lock`), so a list of what
    touches what would miss some. main and the nightly would still need them all.
  - The bundle's universal build (10 min) or the Release iOS build (4) on main alone: what breaks there would show only
    after a merge.
