**Message kind 59 is claimed for Trackpad Only (2026-12-28, branch `kind-59-trackpad-only` from main at d46c44f).**
Noah wrote on pull request #558 that its kind 51 becomes 59 and that he holds 59 for it: 51 is the Face ID unlock on main. The registry had 59 as
held "until Noah has answered it".

- The registry's line is a claim now: `trackpadOnly`, #558's own name for it, owner #558, sent only to a Mac whose window list says `trackpad`, as #558
  has it. A claim may be ahead of the source, so nothing else has to be there yet. Whoever takes 59 for anything else fails `wire-registry`.
- #558's two other additions, `WindowList.trackpad` and `InputEvent.nudge`, get their lines in the draft that builds on it: what the pointer may move
  over is still to be worked out there (Noah's fifth answer).
- The registry's two mutants about a held number use 60 now, which is still held.
- `line-break-field`'s mutant "kind 57" no longer compiled, since native touch took 57: it is "kind 250", one of the numbers kept for the mutants. The
  same line is in #774, word for word.
- No code changes: a comment in StreamMessage.swift, docs/COMPATIBILITY.md, the registry, two checks' mutants.
