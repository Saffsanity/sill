**When files arrive on the iPhone or iPad, an Open button beside Show opens their folder (2026-12-27, branch `files-open-button` from main at 8ac07f8).**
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
