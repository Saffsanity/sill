# `harness-photos`

**Checks:** the rules `Scripts/harness-photos/photos.py` keeps by itself, with a made-up list of simulators and nothing booted: the agents' four simulators by name, screen and runtime (the Duo on iOS 27.1 alone, the iPads and the iPhone on 27.3), `--device ipad` as the iPad Pro; a simulator of another name, on another runtime, missing or there twice refused; any other booted simulator seen; a case without `-SillLayout`, with an argument that dials, pairs or sends input, with a Duo's size, hinge, pose or `--then` on another device, or a name used twice refused; which fake screens the harness draws a quarter turn round on each device (LayoutHarness.Fit's rule), so that their photos are turned back; and every `*.cases` file read for the device its own comment names, each argument one that the app or its packages read

**Compiles:** nothing: `check.py` (Python), which imports `Scripts/harness-photos/photos.py` and reads the `*.cases` files, `iOSClient/` and `Sources/`
