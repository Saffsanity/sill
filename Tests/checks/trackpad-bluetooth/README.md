# `trackpad-bluetooth`

**Checks:** Authenticated frame round trips and rejection, cumulative movement recovery, rejection of duplicate and out-of-order input, button and scroll ordering, bounded buffering during a transport stall, and which writes the Mac takes: one phone's from its first empty frame on, a batch whole or not at all with nothing changed by a refusal, and none once the writes stopped coming.

**Compiles:** `Sources/StreamProtocol/Input.swift` and `Sources/StreamProtocol/TrackpadBluetooth.swift` with `main.swift`. Run with `Tests/checks/trackpad-bluetooth/run.sh`.

The check does not exercise Core Bluetooth, macOS input injection, or how the cursor feels during a continuous stroke. Those require the Mac and iPhone.
