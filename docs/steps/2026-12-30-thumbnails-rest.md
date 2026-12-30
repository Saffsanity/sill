**The Mac takes no pictures of its windows for a device whose person has left Sill (2026-12-30, branch `thumbnails-rest` from main at 6861903).**
Found by reading. While a device is connected the Mac takes a thumbnail of every window every 6 s, and of the streamed one every 2 s
while it moves. `WindowCatalog.thumbnailsWanted` was there to stop them "while nobody is looking", and was set true at the first
device and never false. Since 2026-12-23 a device says when nobody sees its picture (kind 65, 3 s after its person left Sill): the
picture, its encoder, the ticks and the pointer stop then. The thumbnails went on: for the half minute Sill stays connected in the
background, and for a whole call on the device's microphone.

Now (`ThumbnailsRest`) none is taken while every connected device has said so. One that has not said it, from before kind 65 too, is
looked at, and gets them all as before. Back in Sill a pass runs at once; the device kept the ones it had, those due are taken and
those that changed are sent. The window list itself is still read every 2 s.

What it saves, by the code's own intervals: with 12 still windows two captures a second, with 20 about 3.3, each a ScreenCaptureKit
screenshot and a JPEG, for as long as the device is away. A capture's own cost was not measured. It costs nothing.

Not in it: a device that hides its window list while it streams (thumbnails off, Full Screen). It cannot say so yet: that needs an
optional field in kind 65, sent only to a Mac whose list says `deviceTakes` 2 (docs/COMPATIBILITY.md), and an iPhone and iPad app
after 0.8.0. `ThumbnailsRest` is where it would be read.

Verified: `thumbnails-rest` (13 rules, 20,000 random lives of up to four devices; 9 mutants), `catalog-look`, `repo-rules`; the
changed files type-check in the whole module. Not verified: with a device. A test host asks ScreenCaptureKit for nothing.

For Noah: connect, leave Sill for ten seconds with another window on the Mac changed meanwhile, come back. Its thumbnail is right a
second or two after the picture.
