**Opt in to higher frame rates away from home (2026-12-17, branch `away-promotion` from main at 43765e50).**

Sill's Settings offers **High Frame Rate Away** under **This iPhone** or **This iPad** on displays above 60 Hz.
The preference is off by default and belongs to the device. Over a VPN or the internet, turning it on lets Sill
ask for up to 120 fps. Turning it off restores the 60 fps request. Either change reaches the active session in the
existing viewport message. At home and by direct address, the request follows the screen as before.

Low Power Mode still limits the request to 60 fps. The Mac's Frame Rate setting and the away Quality and Resolution
settings still govern the stream. The Settings footnote describes the device's request and the opt-in's data cost.

The `remote-rules`, `viewport-bounds` and `repo-rules` checks passed, as did the unsigned Debug build for the generic
iOS Simulator. The frame rate tests cover every route, Low Power Mode and display limits.

For a live check on a ProMotion device, connect over a VPN or the internet, choose Retina for away connections
and allow 120 fps on the Mac. With Low Power Mode off, toggle **High Frame Rate Away** on and off while streaming
moving content. The device should request 120 and 60 fps respectively, and the Mac's stream readout should report
the resulting rate. With the switch on, turn Low Power Mode on and back off to check the same limits. Confirm actual
frame delivery with the Mac's device readout on a link that can sustain the chosen quality.
