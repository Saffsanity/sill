# `trackpad-bluetooth`

**Checks:** Authenticated frame round trips and rejection, cumulative movement recovery, rejection of duplicate and out-of-order input, button and scroll ordering, and bounded buffering during a transport stall.

**Compiles:** `Sources/StreamProtocol/Input.swift` and `Sources/StreamProtocol/TrackpadBluetooth.swift` with `main.swift`. Run with `Tests/checks/trackpad-bluetooth/run.sh`.

The check does not exercise Core Bluetooth, macOS input injection, or how the cursor feels during a continuous stroke. Those require the Mac and iPhone.
