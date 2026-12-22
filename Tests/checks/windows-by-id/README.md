# `windows-by-id`

**Checks:** a list of windows keyed by their IDs (`WindowsByID`, issue #380): one listed twice taken once, the first of the two, and no trap; 2,000 random lists; the Mac's catalog and a device's own list using it, read as text

**Compiles:** `Sources/StreamProtocol/WindowsByID.swift` with swiftc (it reads `Sources/SillHost/WindowCatalog.swift` and `iOSClient/StreamClient.swift` as text)
