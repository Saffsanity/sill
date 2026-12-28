**In a call that goes on after you leave Sill, you hear the Mac too (2026-12-28, branch `leave-sound` from main at d46c44f).**
Noah asked for the defects named before Live Activities were merged (#725) to be mended. This was one: "The Mac's sound still stops
as you leave Sill, also in a call that goes on through your microphone."

- **The cause, in two places.** On the device, `PictureInPicturePolicy.soundHeard` knew two ways to be heard, Sill in front and Picture in
  Picture; with neither, AudioOutput plays silence, although the microphone's voice engine runs on. And 3 s after Sill is left the
  device tells the Mac that it takes no sound (kind 65), so none came either. So the others in the call heard a person who no
  longer heard them.
- **Now**: `LiveActivities.hearsMac`: the Mac's sound goes on exactly as long as the microphone does away from the screen, under the same
  card. It plays in the engine that runs already, so iOS's echo cancellation keeps it out of the microphone, and the device goes on
  asking the Mac for the sound alone, `{"picture":false}`, which every Mac that reads kind 65 knows. Nothing is new on the wire.
- **What ends it**: Stop Microphone, swiping the card away, a call on the device, the app on the Mac letting the microphone go. Mute
  mutes it. No switch of its own: Live Activities › Your Microphone is the one, and its sentence says so now.
- **Without the microphone** the sound still stops as Sill is left. iOS allows it to go on (the audio background mode), but that is a
  feature with a switch, a player on the Lock Screen and a session that no longer ends after 30 seconds: Noah's to decide.
- **Costs**: about 25 KB a second at most and the decoding, only during such a call; no picture.

Verified and not verified: the pull request says. Only a real iPhone in a call shows it.
