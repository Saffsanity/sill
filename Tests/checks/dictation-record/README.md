# `dictation-record`

**Checks:** the Debug builds' dictation record (`DictationRecord`, Dictated Line Breaks; Settings › This ‹device› › Keys › Copy Dictation Record): each call kept by its shape alone (its name, its characters counted by grapheme, its line breaks with "\r\n" one, whether it was a Return on its own, a range's length, the milliseconds since the call before, the input mode's language, whether iOS expected dictation), and no line of the record, nor the text copied, ever holds a character of the text handed over (3,000 random texts of letters, CJK, emoji, accents and breaks); at most 600 calls kept, the oldest going first; cleared, nothing; the button's words and its footnote's count; then `release.py`: the file is inside `#if DEBUG` whole, and every other use in `iOSClient` lies inside an `#if DEBUG` block, so a Release build has none of it

**Compiles:** `iOSClient/DictationRecord.swift` (`module.txt`, `-D DEBUG`); `release.py` reads `iOSClient/*.swift`
