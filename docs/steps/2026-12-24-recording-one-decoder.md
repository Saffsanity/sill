**A recording keeps one sound decoder, not one for every change of the sound's source (2026-12-24, branch `recording-one-decoder` from main at c325b0c).** Draft #654. Built on notlikki's #644 (issue #643), whose commit is merged here. The fault is real: with Record Sound on, each new epoch (another app's window picked, the Desktop, Send Audio turned off and on) made an AudioDecoder that `StreamRecorder` kept until Stop. It is small: about 70 KiB each, measured on the Mac with 256 of them, so a hundred changes in one recording are about 7 MB, given back at Stop.

- Sound: the Mac sends an epoch's format before its first packet, on one ordered connection, and the server drops packets of an epoch that is not the newest format's (`StreamServer.broadcastAudio`); the recorder takes both on its one queue. A session's end ends the recording, so epochs never start over inside one, and past their wrap at 65,536 the newest is still the only one wanted.
- Added: the rule as a pure type, `SoundDecoder` (iOSClient/RecordedSound.swift), so `Tests/checks/recording` holds it: one decoder alive over 70,000 changes, a repeat keeps the decoder and its state, a format that makes none leaves the one before.
- What still grows with each epoch: the timeline's `formats` and the sound track's last seq, a few numbers each. Left.
- #631's frame rate is another matter: nothing here touches the live playout or the picture.

Verified: `recording` 415 checks with 6 new mutants, all caught; `StreamRecorder` type-checks for the Mac with the real AudioDecoder. Not verified: memory on an iPhone or iPad.
