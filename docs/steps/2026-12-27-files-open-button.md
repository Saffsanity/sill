**When files arrive on the iPhone or iPad, an Open button beside Preview (first: Show) opens their folder (2026-12-27, branch `files-open-button` from main at 8ac07f8).**
Noah, after receiving files on his iPhone: "the prompt should not just say show. There should be another button called open,
which would open the file folder in files so that they can do whatever they need to from files instead of having to navigate
there themselves."

- **What the buttons do.** Show, as before: the first file in Quick Look over the stream. Open: the folder From ‹Mac› in
  Files' own browser, inside Sill (the system's document picker, started there). A file tapped there opens in Quick Look.
- **Not the Files app itself.** The only way found into the app at a folder is the scheme `shareddocuments:`, which Apple does
  not document and whose engineers say not to ship. What was read, and why the document browser is no way either:
  docs/files-plan.md §8.4, "Open". Whether to use it all the same is Noah's to decide; it is a few lines in
  `StreamClient.openReceived`.
- **When they show** (`DeviceFilesCopy.receivedButtons`, pure): while a kept file is still where it was saved. With Save Photos
  and Videos to Photos on, a transfer of photos alone leaves nothing there, and Show had nothing to show; neither button then.
- **Where they live.** `FilesOverStream`, behind the stream's screen: the chip that held Quick Look goes 12 s after the
  transfer, so what it presents could go with it (by the code; not seen happen). The notice now waits while either is up, then
  has its 12 s again. While either is up a hardware keyboard's keys no longer go to the Mac (`Taker.files`).
- **The chip's form.** One row where the words fit on one line beside the buttons, else the words above the buttons, and Save
  to Photos on a row of its own where three do not fit. Measured with the system font at the chip's largest text (17 pt; it is
  capped at xxLarge), three buttons in a row: 353 pt in English, 452 in French; on two rows 187 and 259. The Duo's cover
  gives 450 upright.
- **Verified.** `files` (650 checks) and `hardware-keyboard` (115); every mutant's pattern matches once; both new or changed
  views type-check, Debug and Release.
- **Not verified.** The mutants, the app's builds and the photos (`Scripts/harness-photos/files-open-*.cases`) wait for a quiet
  Mac. That the picker really starts at the folder (Apple: it "tries to"), and what its touch-and-hold menu offers there, is
  for the photo `open-folder` and for a hand on a device.

**Preview, Open and the folder icon (2026-12-27, same branch, main at 4fb81d8 merged in).** Noah: "show should move to preview.
And then you can use the word open. And if the word open doesn't fit, you can use a files icon or something along those lines."

- **Words.** Show is Preview: on the notice and for VoiceOver. No other place had a button of that name for this (the Live
  Activity's card, #725, has none).
- **When Open is an icon** (`DeviceFilesCopy.receivedRows`, tried in order by `FileChip`): all buttons on one row with the word;
  the same with the icon; Save to Photos on its own row, with the word; and with the icon. So the icon comes before anything
  leaves the row. The icon is a folder drawn in `FileChip` (`FolderIcon`), as high as a line of text and growing with it.
- **Measured** (`files` holds the table: 9 languages, the default and the largest text, six widths; Preview and Open in Apple's
  own words, Save to Photos in languages-2's). Preview and Open alone always fit as words: at most 220 points, and a 320 point
  screen gives 282. The icon shows only beside Save to Photos, in 14 of the 216 cases. In English that is one: a single
  photo on a 320 point screen. On the Duo it is French with several photos, closed. German at the largest text has it at
  402 and 440 points.
- **French with several photos at 320 points** did not fit even alone on its row at the two larger text sizes (up to 323
  points in 282) and would have been cut: on its own row Save to Photos may now take two lines.
- **Text size.** The notice stops growing at xxLarge (17 pt), as before; nothing is shrunk (the smallest text is iOS's own, 12 pt).
- **Translations.** This branch has no catalog. "Preview" and "Open" are not in languages-2 yet; the words measured are
  Vorschau/Öffnen, Aperçu/Ouvrir, Previsualizar/Abrir, Pré-visualizar/Abrir, プレビュー/開く, 미리보기/열기, 预览/打开, 預覽/打開.
- **Verified for this part.** `files` (997 checks), `hardware-keyboard` (115), `repo-rules` (13 of 13), the four changed files type-check
  in Debug and Release, every mutant's pattern matches once (157), and the rows' layout drawn off screen on the Mac with
  stand-in buttons. The mutants (5 more), the builds and the photos wait with the ones above.
