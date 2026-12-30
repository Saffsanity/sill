# Sill in every language: the plan

2026-12-21. Noah, 2026-12-15, in his list for the next version: "Full global language support". On 2026-12-08:
"Localization should target a post 0.7 release." No code is in this branch. Counted in `test-build-071` at 6fbe25b6
(main plus the open drafts of 0.7.1, the newest words); pull requests read at #474 6ecc3595, #308 25331066,
#238 f5f91b4a and #317 82d1a583. How the counts were made, and how sure they are, is at the end.

## The plan in short

- Both apps hold about **1,760 different sentences and labels, about 13,000 English words**. Today only about 200 of
  them could be translated without touching the source.
- **#474 (Japanese) is sound and becomes the base**, as Noah answered on it on 2026-12-15. It has the machinery, and
  its keys cover 1,110 of the 1,757 (63 %). Most of the other 647 are words of 0.7.1's drafts.
- The order Noah posted stands: **#317, then #474, then Simplified Chinese (#308) and Traditional Chinese (#238)**.
  All of it comes after 0.7.1 is out.
- English stays the key. That keeps every check that compares a sentence working, and a missing translation shows
  English.
- A new check fails CI on a sentence that cannot be translated, or that has no translation.
- Languages after those three are drafted by an agent and marked as needing review until a native speaker has read
  them.
- About 14 agent runs to a release with Japanese and both Chinese; about 1 more per two or three languages after.

## 1. What there is to translate

### In the apps

| Where | Different texts | With a name or number in them | Not in #474 |
|---|---:|---:|---:|
| **iPhone and iPad** | **886** | **397** | **307** |
| The Settings panel and its rows | 336 | 111 | 185 |
| Connect screen, pairing, addresses | 192 | 110 | 20 |
| The tour and What's New | 134 | 40 | 9 |
| Files, clipboard, recordings | 106 | 66 | 19 |
| The stream screen, the bar, the key row, menus | 90 | 21 | 8 |
| Stats for Nerds | 83 | 56 | 74 |
| **Shared by both apps** (StreamProtocol) | **243** | **121** | **131** |
| **Sill for Mac** (Sill.app and the host) | **717** | **173** | **219** |
| The Settings window | 190 | 33 | 20 |
| Update Now and the update check | 162 | 79 | 52 |
| The menu bar menu | 126 | 25 | 13 |
| Darkening, locking, the firewall, the capture, the keychain | 126 | 22 | 28 |
| Permissions, camera, microphone and controller set-up | 102 | 8 | 92 |
| The pairing window | 38 | 10 | 2 |
| **Both apps together**, each text once | **1,757** | **675** | **647** |

The rows of a part can add up to a little more than its total: a text used in two places is counted in each.

What makes them hard:
- **Pieces of sentences: 171** begin or end in the middle of one (" is on: swipe … for the arrow keys."). 55 are the
  tour's, whose rows mix plain and bold words; 17 are Stats for Nerds'; 13 the Settings panel's footnotes. The
  Settings menus' summaries are lists put together from parts ("Send Audio, Mute, the microphone to your Mac").
- **Counts: 31 places** choose between one and many in the code, 9 of them by gluing an ending ("tr" + "y" or "ies"),
  and about 40 sentences hold a number before a noun.
- **Names: 367** have the Mac's or the device's name put in ("Update Sill on ‹Mac› to share this ‹iPad›’s camera with
  it."), 201 have two or more things put in, and 40 use a possessive ("‹Mac›’s"). `UnlockPolicy.Copy.macs` and
  `RecordingPolicy.Copy.macs` make "‹Mac›’s" in the code before the sentence is built, which no language but English
  can use.
- **Sentences that name a control: about 160** name one of Sill's own ("turn on Share Camera"), and about 40 name a
  place of Apple's ("System Settings › Privacy & Security"). A translation must use the control's own translated name,
  and Apple's exact words.
- **VoiceOver: about 100** are only spoken.

### Outside the source's sentences

| What | Count | Now |
|---|---|---|
| Permission prompts (Info.plist) | 5 on the device, 3 on the Mac, 1 for Sill Camera | #474 has 3 and 3; Face ID, the microphone and Sill Camera are new, and the camera prompt's words changed |
| Notifications | none: neither app posts one | nothing to do |
| Alerts | 3 places, all SwiftUI | counted above |
| Widgets and the Control Center control (draft #547, not in the test tree) | about 15, and 4 link errors | needs a catalog of its own (section 2) |
| Contributors' credits on the Thank You page | 47 | stay English (suggested) |
| Sill's log on the Mac | about 860 lines | stays English |
| Pairing from the terminal, the CLI | about 75 lines | stay English |
| App Store | description 3,951 characters, promotional text, subtitle, keywords, What's New each release | English (U.S.) only |
| The site | 6 pages, about 12,900 words, half of them the support page | English only |

## 2. The mechanism

**One String Catalog per app, in the app's main bundle, English as the key.** #474, #308 and #238 all came to this
separately.

| | iPhone and iPad | Sill for Mac |
|---|---|---|
| Catalog | `iOSClient/Localizable.xcstrings`, `InfoPlist.xcstrings` | `Packaging/Localizable.xcstrings`, `InfoPlist.xcstrings` |
| Who compiles it | Xcode, as it builds | `Scripts/make-app.sh`, with `xcrun xcstringstool compile` |
| Who finds the strings | Xcode, for the app's own; StreamProtocol's are added by the script | `Scripts/sync-strings.sh` |
| Languages listed in | the project's `knownRegions` | `CFBundleLocalizations` in `Packaging/Info.plist` |

SwiftUI's own literals (`Text("…")`) are looked up by themselves. A sentence held in a `String` (a policy's `Copy`, an
AppKit menu, a status line) must become `String(localized: "…")`. That is most of the work: only 285 of the 2,212
places are plain SwiftUI literals.

Tried on this Mac for this plan, in a tiny package and app:

- **Works with the build as it is.** A `String(localized:)` in a package's module finds its words in the app's main
  bundle, so StreamProtocol and SillHostCore need no resources of their own.
- **`Bundle.module` is not worth it.** Today's SwiftPM does compile a module's catalog, but make-app.sh would have to
  copy each bundle in, every `Text` would need `bundle: .module`, and the app ends with a fatal error when the bundle
  is missing.
- **A missing translation shows the English**, and so does a language Sill does not have (French asked for, English
  shown).
- **Plurals work**: from one key, Polish gave "1 plik, 2 pliki, 5 plików, 22 pliki". It needs the number itself in the
  key (`%lld`); a number turned into text first (`%@`) cannot be inflected.
- **Word order works**: the same key gave Japanese the Mac first and the count last.
- **Numbers change**: `\(7455)` in a localized string prints "7,455". Ports, years and build numbers go in as
  `String(n)`.
- **`xcstringstool` puts every state in the app**: "translated", "needs review", "new" and "stale" alike. What may ship
  is for our check to decide, not the tool.
- **Previews in another language without running Sill.app**: the compiled `.lproj` folders beside a bare binary are
  found (tried with the tiny one), so `.build/release/SillMenuBar` should draw its panes in Japanese. Remove them after:
  the bare binary then follows the Mac's language.
- **Size**: Japanese is about 0.1 MB in each app.

To take from each pull request: #474's script and its rule for StreamProtocol's keys; #238's `InfoPlist.xcstrings` for
the Mac (one kind of file for a translator, in place of #474's `ja.lproj/InfoPlist.strings`), its stop with a plain
error when Xcode's tool is missing, and its CI step that builds Sill.app and looks for the languages in it.

Widgets are a separate bundle: `iOSClient/SillWidgets/` gets its own small catalog. Sill Camera's prompt goes into the
extension's own `InfoPlist` strings, before make-app.sh signs it.

**No language switch inside Sill.** Once an app has two languages, iOS shows Language in its page in Settings, and
macOS under Language & Region › Applications. Sill can offer a row that opens that page (question 5).

## 3. What stays English, and how the checks survive

- **What goes over the wire.** A Mac and a device can have different languages and different versions, so every string
  sent stays as it is, in English: `VirtualDesktopState.note`, the menus' `note`, `Goodbye.message`,
  `PairResult.message`, the files' `message` and an address's `via` ("Router", "VPN (…)"), which the device also
  compares. Because the English is the key, **the device can look a received sentence up in its own catalog** and show
  it translated, or as it came when it does not know it. No change to the wire, and it works with every older Mac.
  Only sentences without a name in them can be looked up; the others stay English.
- **Logs.** Sill.log, `print` lines and the update's log reasons. Support reads them, and the Log window recognises
  lines by their words ("client "). A few sentences go both to the screen and to a log line (the reasons Update Now
  gives, "through Tailscale"); #474 leaves those lines half Japanese. They need an English copy for the log.
- **Test hooks and harness words**: `SILL_TEST_…`, `-Sill…`, the DEBUG samples and mocks.
- **What macOS answers**: `FirewallRule` and `LidLock` read the output of Apple's tools. Not ours to translate.
- **Names**: Sill, Sill Camera, Sill Microphone, the app icons' names, people's names.
- **Copied figures** (Stats for Nerds' Copy, the log's Copy): English, for support.

**The checks.** 57 of the pure checks compare whole sentences, in 440 places, and 41 mutant scripts quote them, in 124.
With the English as the key they keep working unchanged: a check's binary has no catalog, so `String(localized:)`
gives the key back. A symbolic key ("settings.camera.footnote") would mean rewriting all 440. The cost of English keys
is that correcting an English sentence makes a new key; a small script moves the translations over and marks them for
review.

**Code that reads its own words** must stop first. #317 does this for the connect screen's status line. A search
of the test tree for sentences compared in the code found only the ones #317 replaces, and `via` above.

## 4. Layouts, right-to-left, numbers, keys

**Long words.** The bar's labels are 11 pt under the icons, in buttons 66, 64 or 56 pt wide (44 at the narrowest).
Measured widths:

| Language | Apps | Keyboard | Settings | Menus | Desktop |
|---|---:|---:|---:|---:|---:|
| English | 28 | 51 | 45 | 36 | 45 |
| German | 28 | 45 | **73** | 36 | **68** |
| Russian | **71** | 66 | 61 | 33 | **76** |
| Japanese | 22 | 53 | 22 | 42 | 63 |
| Simplified Chinese | 22 | 22 | 22 | 22 | 22 |

Bold does not fit the widest button. The upright iPhone's bar shrinks a label to 85 % and then cuts it; the other bars
have no rule at all, so a long label wraps or spills. The window's lights are 10 pt in 60 pt: Japanese "full screen"
is 67.

- **The bar and the lights**: one line, shrunk to 75 %, and a comment in the catalog telling the translator the width.
  Where the usual word is too long, a shorter one is chosen, as for a tab bar.
- **The key row**: `esc`, `tab`, `ctrl`, `opt`, `cmd`, `shift` stay as they are printed on Apple's keyboards. Their
  spoken names are translated with Apple's words.
- **The Settings panel**: rows and footnotes wrap already. "Hold to Show Window Controls" is measured by three English
  lines written in the code (`ThumbnailHold.titleLines`); it must measure the translated title. The segmented pickers
  need a look each.
- **The Duo's cover**: the animated styles' text shrinks to 60 or 70 %, enough for "charging" but not for a sentence.
- **Sill for Mac**: the Settings window is 520 pt, the pairing window 440, the menu's card 300, all with wrapping text.
  A menu widens by itself.
- **Chinese and Japanese do not test the room.** #474's text has 0.6 of the English characters and #308's 0.4, each
  nearly twice as wide: Japanese takes about the room of English, Chinese less, and both may break anywhere. German
  is the test, whether or not it ships first.
- **Photos**: a harness case takes `-AppleLanguages "(ja)" -AppleLocale ja_JP`. `-NSDoubleLocalizedStrings YES` doubles
  every string before any translation exists, and `-NSShowNonLocalizedStrings YES` shows what was missed in capitals.
  Doubling garbles keys with plural forms; ignore those.

**Right-to-left (Arabic, Hebrew).** Its own later step. SwiftUI turns rows round by itself, and the Settings pane
already allows for it (`SettingsPane.swift`). What must not turn round: the picture, the trackpad, the arrow keys, the
Duo's cover (the camera does not move), the full-screen swipe from the left edge. Six back and forward arrows are drawn
as left and right. No one has asked for either language yet.

**Dates and numbers.** Few, and most use the system's formats. Lists are joined by hand with ", " and " and "; the
system's own list format would add a comma in American English ("A, B, and C"), so the English would change. Lists
become keys of their own ("%@ and %@") instead.

**Text from the Mac** (window titles, app names, menus) is already in the Mac's language and is never translated.

## 5. Languages, translators, and the check

### Which first

What the numbers say, up to 2026-12-21:

| Signal | Count |
|---|---|
| Issues by others | 158, from 109 people; 3 have Japanese, Chinese or Cyrillic text in them, the rest are in English |
| Pull requests that translate | 4 from 4 people: Japanese 1, Simplified Chinese 3 (one closed), one of those with Traditional Chinese too |
| Issues that ask for a language | 1: Traditional Chinese |
| Mail, from the triage notes | 1 asks for Simplified Chinese and offers help; 1 was written in Chinese, 1 in Korean |

People who write in English do not show which language they would rather read. App Store Connect does: Analytics ›
Metrics, downloads by territory. It was not read for this plan.

1. **Japanese, Simplified Chinese, Traditional Chinese**: people have written them.
2. **German, French, Spanish, Korean**: large App Store languages. German also proves the room, and Korean has a user.
3. **Portuguese (Brazil), Italian, Dutch, Turkish, Polish, Russian, Ukrainian**: the last three prove the plural forms.
4. **Arabic, Hebrew**: with the right-to-left step.

### Who translates, and how without Xcode

- An agent drafts a language from the catalogs, the glossary and the English comments, and marks every sentence "needs
  review". A native speaker reads it and changes the state to "translated".
- The glossary, `docs/localization-glossary.md`, holds Sill's own words per language (Virtual Desktop, Remote Access,
  the names of the switches), Apple's exact words for the places named, and the tone. #474's choices start it.
- A translator without Xcode gets one table per language: `Scripts/strings.py export de` writes a CSV with the English,
  the translation, its state, where it shows and its comment; `import` puts it back and refuses a broken placeholder. It
  opens in any spreadsheet and can be sent by mail or attached to an issue. The catalogs are plain JSON too, for people
  who prefer a pull request.
- No translation service. It would be another account and another place with rights to the repository.
- The Thank You page credits translators.

### When a translation is missing

It shows English, never a key or an empty label (tried). A sentence half in English is only possible where it is still
built from pieces, which is why section 7 rewrites them.

### The check: `Tests/checks/localization`

`xcstringstool extract` reads the source without compiling it: 110 files in 0.14 s. On #474 it found nothing that is
missing from its catalogs. It does not see 96 of their keys: 80 are the tour's bold and plain pieces, the rest labels
chosen between two (`Button(on ? "A" : "B")`). Those the check looks for as plain literals instead. So it needs no
build and runs with the others in CI. It fails on:

1. a localized sentence that is not in the catalog, or a catalog key no longer in the source;
2. a sentence for people that is **not localizable**: a plain literal in a `Copy` or `Words` type, an AppKit title, a
   status line. The reader made for this plan's counts becomes this rule. A line that means to stay English says so
   (`// English: log`);
3. a shipped language with no entry for a key. "Needs review" passes, so a feature lands with its drafts;
4. a translation whose placeholders differ from the English;
5. a count passed as text, or a language without all its plural forms;
6. a localized sentence in a log line or in a message's field.

On a pull request from a fork, rule 3 only prints the list, so a contributor is not asked for languages they cannot
write; we add the drafts. The release script runs every rule and stops.

## 6. #474, Japanese, and the other three

**What it does.** The catalogs for both apps, `Scripts/sync-strings.sh`, the step in make-app.sh, 121 files, 1,264
keys, 1,228 of them in Japanese. The other 36 are names and units left as they are on purpose.

**Is it sound? Yes.**
- Its catalogs are complete against its own source: 0 keys missing. 0 placeholder mistakes in Japanese; 0 sentences
  translated two ways between the apps.
- 70 sentences read, picked at random: natural, consistent, with Apple's own terms (ウインドウ, 設定, ペアリング). That is
  an agent's reading, not a native speaker's.
- Its changes to the host were read for words that go over the wire: those stay English.
- It merges into main today with no conflict.

**What is left to do on it**, none of it a reason to refuse:
- 647 of the test tree's texts are not in it.
- 67 of its keys are still pieces of sentences, mostly the tour's. Japanese copes; German and Polish will not.
- 5 keys carry a count as text ("%@ seconds", "%@ menus"): harmless in Japanese, wrong in Polish and Russian.
- Some log lines come out half Japanese, as its author says (section 3).
- 4 keys still say "movie", where Noah's word is "video" (#557).
- It changes 34 mutant scripts, and its mutants have never been run. **No CI has run on it**: GitHub has held the run
  for Noah's approval since 2026-12-09. #317's was held on 2026-11-06 and lapsed after 30 days with no job run, so it
  needs a new push (its check, or main merged in) before CI can run at all.

**What taking it first means.** Every other language becomes a column in its files. #308's Simplified Chinese already
covers 670 of the test tree's 1,757 texts and #238's Traditional Chinese 439, by key, with no new work. #308 no longer
merges (16 files in conflict), so only its translations are carried over, with its author's commits in the branch.

**When.** Dry-run merges against every open draft of ours:

| | Files in conflict |
|---|---|
| #317 with main, the test tree and each of our 34 open feature and fix drafts | none |
| #474 with main | none |
| #474 with those drafts, one by one | 15 of the 34, in 1 to 3 files each (#570 #567 #564 #557 #550 #547 #543 #542 #541 #540 #539 #538 #536 #417 #415) |
| #474 with the whole test tree | 18: 14 of source, 4 of mutants |

Merged now, #474 makes 15 waiting drafts conflict, and their words still arrive in English only. Merged after 0.7.1, it
is one merge of 18 files, done once, by us. Its author was asked on 2026-12-15 to merge main once #317 is in; 0.7.1's
conflicts are too much to ask of them, so we do that merge in a branch that holds their commits.

## 7. The order of work

Each line is one pull request, small enough to land between features. "Runs" are agent runs, a guess from similar
work.

| # | Pull request | What | Collides with | Runs |
|---|---|---|---|---:|
| 1 | #317 as it is, plus a small check for its status kinds | The connect screen stops judging by its words | nothing open | 0.5 |
| — | *0.7.1 ships* | | | |
| 2 | `l10n-base`: #474's commits, merged with main | The machinery and Japanese. English unchanged | everything open then: do it the day after 0.7.1 | 2 |
| 3 | `l10n-check` | The check of section 5, `strings.py`, the glossary, docs | `ci.yml` | 1 |
| 4 | `l10n-device` | The 0.7.1 words on the device: Settings, camera, unlock, controllers, Stats | drafts on the Settings panel | 1.5 |
| 5 | `l10n-mac` | The same on the Mac: camera and microphone set-up, Update Now, files; English copies for the log | drafts on SettingsPanes, StatusText | 1.5 |
| 6 | `l10n-sentences` | The pieces: the tour's rows as whole sentences with bold marked inside, the Settings summaries, the counts, the possessives | the next tour | 1.5 |
| 7 | `l10n-room` | The bar, the lights, the hold row, the pickers; photos doubled, in Japanese and in German | Duo drafts | 1.5 |
| 8 | `l10n-zh`: #308's and #238's translations | Simplified and Traditional Chinese | catalogs only | 1.5 |
| 9 | `l10n-prompts` | Permission prompts, Sill Camera, the widgets, the received sentences looked up | #547 if still open | 1 |
| 10 | `l10n-store` | App Store texts and screenshots in three languages; the site's front, download and support pages | the site's repository | 2 |
| | **A release in English, Japanese and both Chinese** | | | **14** |
| 11 | `l10n-de-fr-es-ko` | Four drafts, marked for review | catalogs only | 2 |
| 12 | The languages of group 3 | | catalogs only | 3 |
| 13 | `l10n-rtl` | Right-to-left, Arabic, Hebrew | the bar, the Duo | 3 |

After step 3 every new feature brings its own keys and drafts, or CI fails. That costs each feature a little. 0.7.1
alone changes or adds about 590 of the 1,760 texts, so without the check the languages fall behind in one release.

**What it does not do**: translate the docs, the README, GitHub, the release notes on GitHub, or the videos.

## 8. For Noah to decide

Each with the suggestion first.

1. **When?** *Suggested: right after 0.7.1, as the first work of the release after it.* The other way is #474 now, with
   15 drafts to bring up to date.
2. **May a machine draft ship before a native speaker has read it?** *Suggested: yes for a new language, once one
   native speaker has read the connect screen, pairing, Settings and the permission prompts; the rest follows.* The
   strict way is to ship only what a person has read, which will leave most languages waiting.
3. **Which languages in the first release?** *Suggested: Japanese, Simplified and Traditional Chinese.* Then German,
   French, Spanish and Korean. Downloads by territory in App Store Connect could change this order.
4. **Must a new sentence have all its translations before it merges?** *Suggested: yes for our own branches (a draft
   counts), no for a contributor's.*
5. **A Language row in Settings?** *Suggested: yes, one row on each side that opens the system's own language page for
   Sill.* No separate switch inside Sill.
6. **The Mac's log on a Mac in another language?** *Suggested: English, always,* so support can read it.
7. **The site and the support page?** *Suggested: the front and download pages in the first three languages, the
   support page later:* it is half the site's words and changes the most.
8. **The credits on the Thank You page?** *Suggested: the title and headings translated, each person's line in
   English.*

## How the counts were made

- A small reader of Swift source took every string literal out of both apps (11,681), with the call and the type around
  it. DEBUG code, harness hooks, `print` lines and log functions were left out. #474's 1,263 keys marked 1,110 texts as
  certain. The rest, about 2,700 candidates, were read in lists, mostly line by line, partly by the type they stand
  in, and sorted by hand-written rules. Expect a few per cent either way, and more for "pieces" and "names a control",
  which are pattern matches.
- Sentences are counted once per app part, literals joined with `+` as one.
- The proof ran with this Mac's Swift 6.4 and Xcode's `xcstringstool`; the merges were dry runs (`git merge-tree`).
  Nothing of Sill was built, no simulator was used and no translation was seen on a screen.
- Not tried: the right-to-left arguments, a widget's own catalog, a system extension's prompt strings, Xcode 27.0 on
  CI.
