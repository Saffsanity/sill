# Recordings are "videos", and CI builds the iOS app in Release too

2026-12-16, branch `words-and-release-build`, from main at 43765e50.

- The three lines about a recording that still said "movie" say "video": Settings' footnote, the reason when the
  writer gives none, and the note after a recording in several parts (`RecordingPolicy.Copy`). The other copy said
  "video" already. Code names and comments keep AVFoundation's word.
- "Build and check" builds the iOS app in Release after Debug. Debug alone passed a pull request whose Release build
  failed: the code used something declared only under `#if DEBUG`.

Verified: the `recording` check, 403 of 403. The Release build: by CI, on the pull request. Not looked at on a device.
