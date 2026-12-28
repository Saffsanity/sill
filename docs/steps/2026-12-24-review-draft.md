**The App Store texts and App Review's notes for the version after 0.7.0, as drafts (2026-12-24, branch `review-draft` from main at c325b0cff).**

Noah, 2026-12-24: "Once that's all done and the test tree is merged, let's put the app review draft together." And that
everything Apple has to approve be ready ahead, so that a public build can go out quickly.

- `docs/app-store-metadata.md`: the description, keywords, What's New, the review notes, the privacy answers' reasons, what
  the demo video has to show, and Apple's screenshot sizes as its page had them that day (the iPhone Duo's can be uploaded
  now, and are required from April 2027). `{VERSION}` and `{MAC-DOWNLOAD}` stand where the version's name and the reviewer's
  download go: neither was decided.
- The site's privacy and support pages: a draft in the site's own repository (Saffsanity/sill-site#7), each new sentence
  marked "From Sill {VERSION} on", so they stay true while 0.7.0 is the public app. `site/` here is not changed: it takes the
  same text once Noah has read it.
- App Review 2.5.14 (a clear sign while the camera or the microphone runs): iOS's own dot is all that shows on the device
  since 2026-12-23. The reading, and the smallest answer if Apple objects, are beside the notes in section 7.

Verified: each claim read against the code at c325b0cff; the blocks measured by a script; `repo-rules`.
Not verified: anything on a device. What the texts name that Noah has not tried is listed in section 10.

**Read again on 2026-12-26 (main at 8ac07f8, and the open drafts of the next version).** Two things were no longer true: HDR is in main
(#652, the day after the first draft), so What's New has a paragraph on it and the notes name Color; and releases and nightlies
are built with Sill Camera (#648), so a reviewer's Mac download exists. New is section 5's "What changes in these blocks when more
lands": Live Activities (#725) and the first-time setup (#724) each make sentences of the reviewer's notes untrue, and each other part
gets its words, measured, with room for all of them. What's New 2,388 characters, the notes 3,902 bytes; with every part 3,713 and 3,944.

**Made 0.8.0's (2026-12-28, main merged in at d46c44fd0).** The blocks now describe everything meant for 0.8.0, where they described
main of 2026-12-24 with a list of what to add: the list turned round, "If a part isn't in the build" says what to take out.

- **What's New** is in Noah's voice (`VOICE.md`), from version A of the release notes' draft of 2026-12-26, with his own key row, Laptop
  Keyboard, Swipe to Type, Autocorrect and Suggestions, the tour, his sentence on post-quantum cryptography, and no version number.
- **The description** gained Laptop Keyboard, the row of keys, HDR, widgets, and the two links Apple wants with a subscription.
- **The review notes** gained Native Touch, the Tip Jar (and the short paragraph for a version whose products come later), the microphone
  after leaving, and what can be seen without a Mac: only the setup and the list of Macs, so the video has to show the rest.
- `{VERSION}` is gone. `{MAC-DOWNLOAD}` stays, with its two answers beside it: which one depends on whether the Mac app is published
  before the submission.
- App Privacy's reasons took in what #783 had said of the microphone and the camera; that draft no longer changes this file.
