**Japanese for both apps, through String Catalogs, lined up with #308's Simplified Chinese (2026-12-02, branch `ja-localization` from main at 16a7d44).**

What it does: Sill for Mac and Sill for iPhone and iPad show Japanese on a device or Mac set to Japanese, English
everywhere else, unchanged. The machinery is #308's (zh-Hans, opened on an older main), brought onto current main so
that whichever of the two merges first, the other only adds its language.

- **Catalogs.** `Packaging/Localizable.xcstrings` (the Mac: SillMenuBar, SillHostCore, StreamProtocol), compiled into
  Sill.app by `Scripts/make-app.sh`; `iOSClient/Localizable.xcstrings` and `iOSClient/InfoPlist.xcstrings` for the
  device; `Packaging/ja.lproj/InfoPlist.strings` for the Mac's Local Network and removable-volume prompts;
  `CFBundleLocalizations` (en, ja) in `Packaging/Info.plist`, `ja` in the iOS project's known regions.
- **Keeping them current.** `Scripts/sync-strings.sh` (#308's) syncs the Mac catalog from each module's
  `-emit-localized-strings`, and now also adds StreamProtocol's keys to the iOS catalog as `extractionState: manual`:
  StreamProtocol is a package linked into the app, its `String(localized:)` looks in the app's bundle, and Xcode doesn't
  extract a package's strings into the app's catalog. Without them "Its size: 1920 × 1080." and the quality names stayed
  English on the device. The iOS project's `STRING_CATALOG_GENERATE_SYMBOLS` is now NO: Xcode makes a Swift symbol of
  each manual entry, and two of StreamProtocol's keys differ only in case (the device's "Open Apps on the Virtual
  Desktop", the Mac's "Open apps on the Virtual Desktop"), which fails the build. Main's catalog had no manual entry,
  so no symbol was ever made or used.
- **Source.** #308's conversions, three-way merged; code added since its base (the Virtual Desktop, the update pane, the
  0.7 tour, Full Screen, Picture in Picture, the key row, the remote dial's failures) converted the same way: whole
  sentences as keys (the update pane's waits and key words, the tour's Desktop row, the nightly's note became one key per
  sentence), `String(n)` for Ints that aren't quantities, `String(describing:)` for versions, `strong(verbatim:)` in the
  tour for words that are already localized.
- **Stays English.** What a host sends on the wire for a device to show (`VirtualDesktopWords.note` and its parts,
  `virtualDesktopName`, the host's notes), Sill.log and `print` lines, harness output, UpdateAutoPolicy's `.no()` reasons
  (log only), `VersionLabel.spoken`, `ThumbnailHold.titleLines`, the DEBUG mock statuses.
- **Mutants.** The checks whose patterns quote changed lines (tour, phone-key-row, picture-in-picture, touch-hold) were
  matched to the new text; no pattern that applied on main goes unapplied.
- **Main merged, 2026-12-09.** Main's work since 16a7d44 (files, recordings, darkening and Lock This Mac, app icons, the
  key row's Hold to Lock, pinch routing, Touch Mode, Follow the Pointer, the clipboard's images, removable volumes) was
  converted the same way, with whole sentences where a sentence was built from parts (`ClipboardPolicy.Copy`'s
  text-or-image lines, the darkening and lock footnotes, the recording light's spoken line, the Virtual Desktop's
  status). Footnotes made of several sentences join them with `sentenceGap` (" " in English, nothing in Japanese).
  The first pass had missed the toggles' titles in `DarkenPolicy.Words`, `PrivacyPolicy.Words` and the removable-volume
  row, which reach SwiftUI as Strings; they are converted too. The tour's words that checks compare with source text
  (`touchModeTitle`, `holdToLockTitle` …) stay English constants and are localized where they are shown (`word(_:)`).
  The mutants of the 16 checks whose patterns quoted those lines (app-icon, clipboard, darken, file-store, files,
  key-strokes, pen, permission-rows, pinch-routing, pointer-presence, privacy, recording, stream-zoom, tour,
  update-install, virtual-desktop) were matched to the new text; the ten patterns found nowhere are the same as on main.
  The 291 new keys are translated (the app icons' own names stay English), the keys main removed are gone from both
  catalogs, and the new prompts have Japanese too: the device's Save to Photos (`NSPhotoLibraryAddUsageDescription`)
  and the Mac's System Audio Recording (`NSAudioCaptureUsageDescription`).

Learned:
- A word localized for the screen can also land in a log line: `UpdateInstallPolicy.words(Refusal)` inside `logText`, and
  `coolingOffWords` in AppUpdater's print. Sill.log then reads Japanese there on a Japanese Mac. Left as is; a log-only
  English copy would double those functions.
- No Xcode on the machine this was written on: every build, check, catalog sync and the Japanese screenshot ran on the
  fork's GitHub Actions (`xcode-27`), on a branch of the fork's own that adds a workflow; nothing of it is in this branch.
