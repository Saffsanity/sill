**Sill no longer opens itself again right after a question on the Mac's screen is answered (2026-12-27, branch `main-watch-events` from main at 6c51dac).**
`main-watch` failed at its line 495 ("said again for the next hang") in GitHub's runs of #717 and #673, which touch nothing of it. Both the rule
and the check were wrong.

- **The rule** (`ReopenPolicy`, "Sill opens itself again when it is stuck", 2026-12-22). While macOS asks a person something, a stuck main
  thread is held, never reopened. But the 60 s ran on from before the question. When it was answered after a minute or more, and the
  main thread went on with other work before it answered the watch, the next look (every 20 s) saw 60 s and no question, and Sill
  quit and opened itself again. Now the time starts afresh at the end of a question: `Seen.question`, told when a call that
  macOS may ask about comes back (`Crumbs.askedUntil`) and at each look that finds a panel's loop turning. A main thread stuck for 60 s after
  the answer is still reopened, by the same bound of 3 in an hour. It takes a look that falls into the work right after the answer,
  so it was rare; no log of a real Sill shows one.
- **The check** stopped answering the main queue 0.6 s after each hold began, answered or not, and went on with its own work: a stuck main
  thread for real, a millisecond on a quick Mac and longer on a slow one. Now it answers until the watch says so.

**Proven.** On main's code with the check's main thread kept away for 0.6 s at that point, the failure's lines are #717's own, in
the same order. With half a second of work in the same block after the answer, and nothing late, main's code asks for the reopening
too; #673's lines are of that order.

**The check's times.** A hold lasts until the watch has said what it waits for (10 s only ends a watch that never says it), then two looks
more. Half a second of work follows each question, and "not too early" is measured on the watch's own clock: a reopening asked for less than
a second (the check's limit) after the question's end is the fault, however slow the machine.

**Not verified:** a real question of macOS's answered after more than a minute, on a real Mac.

**Verified:** `main-watch` 332 of 332, all 128 mutants caught, 6 of them new (R57 to R62).
