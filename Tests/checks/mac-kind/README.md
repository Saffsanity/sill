# `mac-kind`

**Checks:** what kind of Mac a Mac is (Noah, 2026-12-25: "anywhere that a Mac icon is shown, it should look like the Mac itself"): what the Mac says of itself (`MacKind.said`: macOS's own table of Apple's devices first, asked for real through `ThisMac`, then the firmware's product name, then an Intel model identifier's letters, never a guess), kind 18 with and without the field, read both ways by a reader from before it; what a device keeps (`MacKind.clean`; `SavedMacs.refreshed` and `adding`: a verified word only, kept when the Mac says nothing); the shape drawn (`MacIcon`: each kind its own, an unknown one no particular Mac, every name in SF Symbols); and in the sources (`rules.py`) that the connect screen's rows and tiles and Connection Test draw a Mac through it, and nothing else draws one

**Compiles:** `iOSClient/MacIcon.swift`, `iOSClient/SavedMacs.swift` and `Sources/SillHost/ThisMac.swift` with `Sources/StreamProtocol` (`module.txt`)
