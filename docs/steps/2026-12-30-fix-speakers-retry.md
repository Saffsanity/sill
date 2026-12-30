**Silencing the Mac's speakers is tried again when it fails (2026-12-30, branch `fix-speakers-retry` from main at 6861903).**
With Silence this Mac's speakers too on (off by default), Sill noted the speakers as silent before it knew: the four
steps in Core Audio can each fail, the failure went to Sill.log alone, and nothing tried again until the screen had been
lit and dark once more. Found by reading, in the bug hunt of 2026-12-30.
- The seam now answers whether it worked, and `DarkenPolicy.Speakers.Follow` (pure, in the darken check) goes by the
  answer: again after 1, 3, 10 and 30 seconds, then once a minute, while the screen is dark and the switch on. The
  failure's line is said once in each dark, the success's when it comes.
- Access allowed while the screen is already dark takes effect at the next look, for the same reason.
- Battery: one timer while the speakers should be silent and are not; none otherwise.
- Not done: Settings says nothing of an attempt that failed though Sill is allowed (its warning is for the permission alone).
- Not mended, for it cannot be told from the code: whether the speakers play again when the output device goes (headphones
  unplugged while dark) or the Mac's sound service starts again. Nothing in SpeakerTap listens for either. The mute holds "for the duration of the
  read activity" (CATapDescription.h); whether the reading stops then only a real Mac can say.
- **Untested, for Noah:** the tap itself, as ever: with the switch on and music playing, darken from the iPhone; Sill.log
  says "this Mac's speakers are silent while its screen is dark".
