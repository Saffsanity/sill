# `device-words`

**Checks:** no sentence of Sill for iPhone and iPad says iOS or iPhone on an iPad, or iPad on an iPhone: every one with such a word is chosen by the kind of device right where it stands (`device == "iPad" ? "iPadOS" : "iOS"`, on one line or with `?` and `:` on lines of their own), names both ("iPhone or iPad"), or stands in `said.txt` with why it may stay; `said.txt` holds nothing the source no longer says; the permission prompts name neither; and, where the app has String Catalogs, no translation names a device or a system its English does not.

**Compiles:** nothing. Reads `iOSClient/`, `Sources/StreamProtocol/` and the two files of `Sources/SillMenuBar/` the iOS project compiles too, with `Tests/checks/swift_strings.py`, a reader of Swift's string literals that leaves out comments and `#if DEBUG`.

What it can't see: a word that reaches a sentence through a variable (`"this \(device)"`), and lines of the log, which it knows by the call they stand in (`LOG` in `check.py`).
