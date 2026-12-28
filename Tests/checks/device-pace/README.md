# `device-pace`

**Checks:** which frames of the one stream a device that asks for fewer is sent (`DevicePace`; Noah, 2026-12-27: "render at 120 and only set 90 to 90 and send the full 120 to 120"): 90 of 120 is three of every four, 60 of 120 every second one, 60 of 90 four of six, never less than half; only a frame no later one needs is ever left out, so an encoder that marks none sends every device everything; the gaps between the frames sent, named one by one; display times a little early or late change no count; a picture slower than the device's rate loses nothing; a keyframe always goes; the last frame of a movement goes after all; 2,000 random lives of motion, stillness, keyframes and missed refreshes

**Compiles:** `Sources/SillHost/DevicePace.swift`
