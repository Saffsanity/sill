**An iPad's sentences say iPadOS, and a check keeps it so (2026-12-26, branch `system-name-by-device` from main at 8ac07f8).**
Settings' Picture in Picture footnote said "iOS starts it only while …" on an iPad too, and Stats for Nerds called an
iPad's system "iOS 27.3". Every other sentence with iOS, iPadOS, iPhone or iPad in it was read: the rest choose by the
device already, name both, or are no sentence for people.
- Both choose as Connection Test's words do: `device == "iPad" ? "iPadOS" : "iOS"`, where `device` is the idiom's word
  (`DuoLayout.phoneArrangement`: an iPhone Duo is an iPhone, open or closed).
- `Tests/checks/device-words` (new) reads every string literal the iPhone and iPad app compiles, and its permission
  prompts. A sentence that names one kind of device or its system must choose by the device on its own line, name both
  ("iPhone or iPad"), or stand in `said.txt` with why. Where the app has String Catalogs it also reads every translation: none
  may name a device or a system its English does not.
- `Tests/checks/swift_strings.py`, its reader of Swift's literals, is the file of `Tests/checks/localization` on
  `languages-1`, word for word, so that the two can become one when that branch meets this one.

**For the languages (`languages-1`, `languages-2`, `language-row`).** The footnote is one key there, and changes: its "iOS"
becomes a second %@. Its translations keep their meaning and their state; "iOS" in them becomes %2$@ and the Mac's name
%1$@. At the merge the conflict in `PictureInPicturePolicy.swift` is settled as one `String(localized:)` with the system's
name in a `let` before it. Stats for Nerds' figures are in no catalog.

**Verified (2026-12-26).** picture-in-picture 385 of 385 and stats-for-nerds 313 of 313, the mutants of the old words
caught in both; device-words 4 of 4 rules, 16 of 16 mutants; the three changed files typecheck, Debug and Release.
The take-over above was tried on a throwaway merge into languages-2 at bc1b01f8: its `localization` holds 18 of 18 rules,
`device-words` 4 of 4. **Not verified.** No photo of Settings or of Stats for Nerds on an iPad.
