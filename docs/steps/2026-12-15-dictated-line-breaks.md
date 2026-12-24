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

**What it still got wrong, fixed (2026-12-15, the second pass, key dictated-2).** Noah, 2026-12-15: "Fix what it gets
wrong", quoting the three faults below, and "I do want the caps fixed in this version". What stays: a Return tapped by
hand always sends, at once or within the 45 ms, and a line that ran in Terminal is never typed or run twice.
- **Facts found (UIKit's headers, iOS 27.1 SDK).** `UITextInput.h`: `insertDictationResult:` is optional, and "If they
  do not implement this method, dictation will just insert the most likely interpretation of what was spoken via
  -insertText:": a view that has it gets dictation's text there, where no key ever reaches. `dictationRecordingDidEnd`
  and `dictationRecognitionFailed` say only that listening stopped or failed, never that it started.
  `insertDictationResultPlaceholder` would change how text arrives (a placeholder first) and is not used.
  `UITextInputContext.h` (iOS 16.4): its three properties are read-write, "a way to indicate Scribble, dictation, and
  hardware keyboard input", a hint an app sets, not a state iOS reports. The input mode's `primaryLanguage` is
  "dictation" for dictation's own entry in `activeInputModes` (already read as no keyboard, `TextInputRules.isKeyboard`);
  whether the view's `textInputMode` says it while dictating with the keyboard up is not in any header. Neither of the
  last two is used to decide anything: both are kept in the Debug record, so Noah's minute of dictation says.
- **1 and 3, how a break is told apart.** The view now has `insertDictationResult` (and `insertText(_:alternatives:style:)`,
  `dictationRecordingDidEnd`, `dictationRecognitionFailed`, which only note). Text dictation hands over there is
  dictated: every line break in it goes as ⇧Return at once, a Return on its own and one-character pieces too, however
  slow (`SoftNewlines.Gate.insertDictated`). The hard case, a Return tapped on the keyboard that stays up while
  dictation runs: it comes through `insertText`, as every key does, so it goes by the person's rule and sends. If iOS
  27 still hands dictation's text to `insertText` instead (the record shows which), nothing changes from e706dd1b: the
  45 ms rule decides. A third-party voice keyboard gives no sign an app can see: its "new line" and its own Return key
  are the same `insertText("\n")` from its document proxy, and the input mode names only a language. Its whole-draft
  rewrite (backspaces, then the draft with its breaks in one insert) already goes as ⇧Return. One that streams a
  character at a time, or pauses after the break, still has its first line sent: left as it is, by Noah's rule. The
  record keeps its calls' shapes (reads of the field included), so one can be studied.
- **2, corrections across a break in a chat box.** Kind 56 (`DictatedBreak`, the lowest number free in the handoff's
  claims of 2026-12-15; 51 to 55 are open pull requests'): after an edit's last ⇧Return the device asks, and the Mac
  answers with its number for the focused field only where ⇧Return is a new line and nothing more (`LineBreakField`: a
  multi-line field, `AXTextArea`, of Slack, Discord, both Teams, WhatsApp or Signal, no secure input, no password
  field; read by `FocusedField` from Accessibility, bundle identifier, role and subrole, never the text). Then the
  fence goes back to before that edit (`TextComposition.reopen`, only from where it is, never forward), and a
  correction across those breaks goes as one guarded edit (`{"field":f,"backspaces":b,"text":t}`), typed only while
  that field still has the keyboard; else dropped (`{"dropped":f}`) and the device forgets what it typed. Terminal,
  Messages and Telegram (Option-Return is their new line), a spreadsheet, a browser, any app not listed, an older
  Mac, a synthetic host, input held back, or no answer: no crossing, as before. Nothing of the field's text, app or
  kind leaves the Mac or is logged; the host counts drops as `in.dictated.dropped`.
- **The record (Debug builds only).** `DictationRecord`: while the switch is on, each call's name, characters, line
  breaks, whether it was a Return alone, a range's length, the milliseconds since the last, the input mode, whether
  iOS expected dictation, and what went out (⇧Return, Return, an ask, a guarded correction, the Mac's answer); never a
  character. Settings › This ‹device› › Keys › Copy Dictation Record, under the switch while it is on. The file is
  inside `#if DEBUG`, and `Tests/checks/dictation-record/release.py` fails any use outside one.
- **Found by the random sessions, fixed.** A Return that sent, then the person's backspaces taking the fence back to
  exactly where an older ask's edit ended, let that ask's late yes open a line already sent (a guarded backspace past
  the chat box's empty draft). Each ask now carries how many Returns and Tabs had gone (`Gate.finals`), and an
  earlier edit's yes waits until the edit after it has opened (two edits asked before either answer comes).
- **Verified (2026-12-16, on ae7fbf47's tree).** `swift build -c release`; the iOS app Debug and Release for the
  simulator (Xcode 27.1), and the Release app holds no "Copy Dictation Record" (the Debug one does); soft-newlines 90
  of 90 and its 45 mutants (14 new: dictation's own call, asks, answers, chaining, guarded corrections), text-composition
  205 (R1 to R11 new) and its R1 to R4 mutants (the other 105 patterns match, parse only), line-break-field 75 and 22
  mutants, dictation-record (shapes, 3,000 random texts with no character leaking, 600 kept, reads folded) and 9
  mutants plus release.py's 3, protocol, compatibility 292, repo-rules 13 of 13. Not verified: any dictation (no
  device here), the Mac's Accessibility reading against a real app (no agent reads Noah's Mac), whether iOS 27 calls
  `insertDictationResult` at all.
