**Dictated Line Breaks: #440's review fixed on top of it (2026-12-15, branch `dictated-line-breaks` from main at 43765e5).**
Builds on Wangnov's PR #440 (Soft Line Breaks, #437; its head cb755cd9 merged whole) and fixes what its review
(handoff `next/review-440/REPORT.md`) found before a merge. Noah, 2026-12-15: "Fix the above things please", and
"use Dictated Line Breaks". Still off unless turned on, in Settings › This ‹device› › Keys.

- **Finding 1, a quick Return may not send.** #440 made a Return on its own a line break whenever any edit came within
  45 ms, timed as the main thread handled each edit, so a fast next key or a busy moment turned a Return meant to send
  into ⇧Return. What iOS gives to tell them apart, and what was chosen:
  - The edit's arrival time: UIKit gives none for the text system's edits (`insertText` carries no event; the
    on-screen keyboard and a voice keyboard's `UITextDocumentProxy` both reach the view as plain calls). A hardware
    key's press does arrive first, in `pressesBegan`: a Return pressed that goes to the text system now sets
    `Gate.expectsHandReturn`, and the Return the text system hands over next goes at once, no wait.
  - Dictation's own callbacks (`insertDictationResult`, `dictationRecordingDidEnd`) and the input mode ("dictation"):
    not used. Nothing here shows today's dictation calls them for this view, and dictation and the keyboard are up at
    once (a Return tapped while dictating would count as dictated): neither could be tried on this Mac.
  - How the edits come: the surest sign left. A voice keyboard streams its next words right after the "\n"; a person's
    next key is one character. So a Return on its own still waits at most 45 ms (no longer than #440), and becomes
    ⇧Return only when the very next edit inside that time is text of two characters or more
    (`SoftNewlines.isStreamedFollowUp`, by characters: an emoji or an accented letter is one). A single character, an
    input method's first letter, a second Return, a backspace, a correction, a selection, a click or nothing: it goes
    as Return and sends. Two Returns on their own inside the window wait together and go the same way (a voice
    keyboard's new paragraph). A backspace no longer cancels a held Return: it goes first, as with the switch off.
  - What becomes of a voice keyboard's stream: "line 1", "\n", "line 2" token by token stays one draft as before. It
    splits (the line before the break is sent) when its next token after a break is a single character (a one-character
    Chinese word, "I"), when it deletes or corrects right after the break, or when its next token comes more than 45 ms
    later. Each is the lesser harm, by Noah's rule: a message split in two, never one that will not go.
- **Finding 2, a command could run twice.** #440 left the fence open across a line break sent as ⇧Return, so in
  Terminal (where ⇧Return runs the line) a later correction backspaced over it and typed and ran the line again. Now a
  dictated break makes what came before it final exactly as a Return does: `TextComposition` is main's again, unchanged,
  and the gate only chooses how each break is sent. What it costs in a chat box: a correction that reaches back across a
  dictated break (dictation's capital or full stop for the line before, a voice keyboard's polish of the whole draft)
  is not sent, and those lines stay as first typed, the same as with the switch off today. Corrections after the last
  break still go.
- **Finding 3, the words.** "Dictated Line Breaks", with Noah's footnote (word for word in
  `SoftNewlines.Copy`); the stored key is `Sill.dictatedLineBreaks` (nobody had the old one). The type, its file and
  its check keep their names (`SoftNewlines`, `Tests/checks/soft-newlines`): no person reads them in the apps.
- **Finding 4, off is today's.** With the key row's shift latched, only "\n" and "\t" go as ⇧Return and ⇧Tab again
  (`SoftNewlines.takesLatchedShift`, main's test), switch on or off.
- **Nits.** The Keys group's doc comment names the row. `defaultOn` stays false.
