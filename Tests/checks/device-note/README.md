# `device-note`

**Checks:** a device's own line in the Mac's log (`ClientStats.note`, issue #472): a paired device's alone, none for an empty one, one clean line whatever it holds (a line break, a bidirectional override), 200 characters at most; the field on the wire: left out when there is none, read back, skipped by a host from before it, absent from a device from before it

**Compiles:** `Sources/SillHost/DeviceNote.swift` and `Sources/StreamProtocol/` as one module (`module.txt`)
