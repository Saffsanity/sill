# `soft-newlines`

**Checks:** Dictated Line Breaks (`SoftNewlines`, `Sill.dictatedLineBreaks`, off unless turned on): its name and
footnote in Settings; line breaks inside multi-character `insert`, `unmark` and `replace` go out as ⇧Return and make
what came before them final, as a Return does, so no correction ever reaches back across one (in Terminal, where
⇧Return runs the line, nothing is typed or run a second time) and of such a correction only what follows the last
break goes (`DictatedLines`, Tests/checks/dictated-lines); with the switch off it is refused whole; a
Return on its own from the text system waits at most 45 ms and becomes ⇧Return only when a voice keyboard's next
words (two characters or more) follow inside that time, so a Return typed by hand sends whatever follows it and
however late the main thread handles it (a single character, an input method's letter, an emoji, a second Return,
a backspace, a correction, a selection, nothing), a hardware Return's press going at once; with the key row's shift
latched only "\n" and "\t" go as ⇧Return and ⇧Tab; CRLF and emoji UTF-16 offsets, Korean `retype`, literal U+2028
and Tabs; the switch off sends every Return at once; a Return over a selection goes as Return. Dictation's own call
(`insertDictated`): every line break in it is dictated at once, a lone one and one-character pieces too, a Return
through `insertText` while dictating still sends, a keyboard Return held before it goes by its own rule, and the
switch off types it as `insertText` did. Kind 56, with a Mac modelled as LineBreakField answers: an edit that sends
⇧Return asks once (none to an older Mac, with the switch off, for a Return that went as Return, or for an edit with a
Tab of its own); the Mac's yes opens those breaks and a correction across them goes as one guarded edit, typed, and
stays open; one after them goes unguarded; its no, Terminal, an answer about a document forgotten since, one after
a Return that sent, and another field's yes open nothing; the keyboard moved to Terminal by the Mac's own doing:
the guarded edit is dropped, nothing typed or run, and the device forgets; kind 56's ⇧Return is
`KeyChord.press(Return, shift)` and its `events`. Then 3,000 random sessions typed by hand (every Return sends),
5,000 random dictation, token-stream, chat and Terminal sessions, and 3,000 with a Mac that answers kind 56 at random
moments (the Mac holds what the device holds, or after a correction on final lines all that follows them, no edit but the person's own backspace reaches into a line that was
sent or ran, and nothing is ever guarded in Terminal). Mutants marked #440 put back what
PR #440 had before its review's findings 1, 2, 3 and 4 were fixed.

**Compiles:** `iOSClient/SoftNewlines.swift`, `iOSClient/DictatedLines.swift`, `iOSClient/TextComposition.swift` and `iOSClient/KeyChords.swift` with `Sources/StreamProtocol/*.swift` (`module.py`, `-package-name sill`)
