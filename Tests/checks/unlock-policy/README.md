# `unlock-policy`

**Checks:** when the Face ID / Touch ID unlock chip shows at a locked Mac (only this session's own locked screen, only a session the Mac says is paired, only with a password kept; after a typing not again for 5 s, then "try again"; every combination against an oracle), `mayType` asked again once the check has passed, what may be kept as the password (not empty, 256 characters at most counted as characters, no control character), what is typed (the field cleared first with ⌘A and Delete, then the text, Return down and up; nothing for an invalid one), which kept passwords go when the saved Macs change (only those of Macs no longer saved) and every word

**Compiles:** `iOSClient/UnlockPolicy.swift`
