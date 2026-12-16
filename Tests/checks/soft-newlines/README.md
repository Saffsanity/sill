# `soft-newlines`

**Checks:** Dictated Line Breaks (`SoftNewlines`, `Sill.dictatedLineBreaks`, off unless turned on): its name and
footnote in Settings; line breaks inside multi-character `insert`, `unmark` and `replace` go out as ⇧Return and make
what came before them final, as a Return does, so no correction ever reaches back across one (in Terminal, where
⇧Return runs the line, nothing is typed or run a second time; in a chat box such a correction is not sent); a
Return on its own from the text system waits at most 45 ms and becomes ⇧Return only when a voice keyboard's next
words (two characters or more) follow inside that time, so a Return typed by hand sends whatever follows it and
however late the main thread handles it (a single character, an input method's letter, an emoji, a second Return,
a backspace, a correction, a selection, nothing), a hardware Return's press going at once; with the key row's shift
latched only "\n" and "\t" go as ⇧Return and ⇧Tab; CRLF and emoji UTF-16 offsets, Korean `retype`, literal U+2028
and Tabs; the switch off sends every Return at once. Then 3,000 random sessions typed by hand (every Return sends)
and 5,000 random dictation, token-stream, chat and Terminal sessions (the Mac holds what the device holds, and no
edit but the person's own backspace reaches into a line that was sent or ran). Mutants marked #440 put back what
PR #440 had before its review's findings 1, 2, 3 and 4 were fixed.

**Compiles:** `iOSClient/SoftNewlines.swift`, `iOSClient/TextComposition.swift` and `iOSClient/KeyChords.swift` with `Sources/StreamProtocol/*.swift` (`module.py`, `-package-name sill`)
