# `browser-wait`

**Checks:** the device's network browser left waiting (a Mac at home shown as Remote after about a day, asked for by mail, 2026-12-20): in the foreground a browser that waits with any error but Local Network's PolicyDenied counts as failed 5 s after it began to wait, or at once when Sill becomes active, and is made again as a failed one is (issue #69's back-off and count of failures); the one made at the return from the background is made once more as Sill becomes active if it has not said it is ready, once per return; a model of `-SillBrowserWait 2` (made at 0, 6.5 and 14 s) and of the rows held through it; and, read as text, the glue in StreamClient.swift: the wait's start and end, PolicyDenied left to the status, the look at the wait's end, the failure it becomes, the look as Sill becomes active, which leaves the automatic reconnect's counts alone, and the harness hook

**Compiles:** `iOSClient/DiscoveryPolicy.swift`; reads `iOSClient/StreamClient.swift` as text
