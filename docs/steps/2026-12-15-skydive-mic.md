**Sill Microphone as the Mac’s default input (2026-12-15, branch `skydive-mic` from `microphone` at 5e218f42, #415).**

Some voice apps have no microphone picker. The existing Core Audio watcher now follows the default input too.
Settings › Streaming shows how to select Sill Microphone and how to get the usual input back, even after
turning sharing off. Only the person changes the input in Sound Settings. The receiver still starts capture
on demand. Choosing the default alone does not count as a listener.

Tests/checks/mic-setup covers the advice for each setup state, switch position and default input reading.
docs/DEVELOPMENT.md has the two-room Skydive test for a Mac and device with both builds.
