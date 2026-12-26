**The words of Live Activities' cards can be translated (2026-12-26, branch `live-card-words`, stacked on `live-activities`).**

Sill's card on the Lock Screen and in the Dynamic Island, its Stop Microphone, and the words Sill gives iOS for the files' card were
plain English literals, so no catalog could change them and both cards said English in every language. Each is a whole sentence in
`String(localized:)` now. The English is the same, letter for letter (`live-activities`: its cases are untouched).

- Sill's card is drawn by the widget extension, a program of its own: it finds `LiveFace`'s words only in the extension's catalog
  (`iOSClient/SillWidgets/Localizable.xcstrings`). The files' card is given its words by Sill, so those are in the app's. What the app
  hands to the extension stays data (`LiveFace.what`, a name, a date), never a sentence, so the card is in the language of whoever draws it.
- The catalogs come with the languages (#701, #711), not here: on this branch alone the cards are English, as before.
- `live-activities` has a rule for it, and three mutants: a word added to either card outside `String(localized:)` fails.
- Left as they are: "42%", and the units KB, MB, GB, which Sill's own file card writes the same in every language.

Not seen: a card in another language, on a device or in a photo.

Verified on 2026-12-26: `live-activities` 445 cases and 45 rules; its mutants all caught, one of them new to be: "never asked again" had
survived on `live-activities` itself (its case let the microphone rest in between, which forgets a refusal by another line); a case with the
microphone wanted all the while catches it. `quick-widget`, `quick-open`, `mac-kind` and `repo-rules` pass. With the languages, in a scratch
merge of the test tree, `Scripts/sync-strings.sh` type-checks both apps and leaves the catalogs as they are.
