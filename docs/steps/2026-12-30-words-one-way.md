**Settings say what they do, in one name for each thing, and in every language (2026-12-30, branch `words-one-way` from main at 6861903).**

Noah, 2026-12-30: "a pass to ensure consistent naming and descriptions across all settings and ensure there isn't confusion". This branch holds only
what was plainly wrong or plainly two ways, with one right answer in the apps' own words. What is a matter of taste is a list for Noah, not here.
Words alone: no setting, default, stored name or wire field changes.

On an iPhone or iPad:
- **Picture and Display's note named Frame Rate**, which is on Settings' first page (`SettingsLook.appliesAbove`). Now "The settings above apply to every device…".
- **Frame Rate "is for this iPhone"**, but one over the Mac's limit raises that for every device (`StreamFrameRate.picked`). The first page says so, only
  where the row has a rate over the Mac's limit: with the limit at 120, where it starts, the note is as it was.
- **High Frame Rate Away** names this device's own Frame Rate too, which has held it since 2026-12-27.
- **Fill the Picture** says, as Larger Picture does, that Bring Windows to the Desktop being on leaves it nothing to do (`StageFill` runs for a window that streams by itself).
- **Arrow Keys** no longer promises a place after shift: in a key row of one's own they come at the end (`KeyRowLayout.with`).
- **Share Camera** says it turns off when Sill closes or connects to another Mac, as Share Microphone always did.
- "Settings" that means iOS's is "the Settings app"; Sill for Mac's is "Sill's Settings", capital S. Left as it is: the pairing scanner's sentence, whose
  Portuguese a native speaker corrects in #823.
- VoiceOver's "Not a favorite" and Copy Details for Support were English in every language.

In Sill for Mac:
- "Stream from a virtual display" is **Virtual Display**, as in the menu and on a device; the line under it says that a device which brings windows to the Desktop
  uses that instead. "Sync the Sill Folder with devices", "Devices can run your shortcuts" and "Refresh rate" are in sentence case, as the switches round them.
- **Frame rate limit**'s line: each device has its own Frame Rate, and a higher one picked there raises the limit.
- **Include images** names the switch a device needs, which starts off there.
- **"Nothing is recorded"** is true of the Mac alone: a device can save what it shows as a video. Screen Recording's row and Send audio's line say so.
- The heading **Camera and Microphone (beta)** stood over the camera's section alone, under the microphone's switch. It is over the microphone's, which is first.
- **English in every language until now:** Follow apps in full screen, Crop an upright picture to fill the frame, Match the device, Same as main display, Automatic among the
  refresh rates, every line under a typed size, and the notice screen sharing shows in the pairing window's place.
- Sill.log says Settings › Displays, the page's name, in place of Settings › Virtual Display.

The log and the CLI stay English: `VirtualDesktopSize.words` and `rateWords` are theirs, Settings has its own (`sizeWords`, `rateTitle`), and `VirtualDesktopBudget.encoderNote` is the
log's with `encoderLine` beside it, held word for word alike by `virtual-desktop`. The CLI has no catalog, so its refusals stay English through `String(localized:)`.

`Tests/checks/localization` could not see these: it looked in types named Copy, Words or Notices. It now also reads a constant named for a switch, a note, a footnote or a
title, and the functions of `VirtualDesktopBudget` that Settings shows. Before the mend it failed on them.

**Not verified:** nothing was drawn or photographed. The eight translations of each new sentence are drafts in the tables' own terms (`needs_review`); French "Caméra de continuité" and the
sentences on a typed size are the ones a native reader should look at first.
