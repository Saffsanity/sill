/// Whether the windows' thumbnails rest: nobody looks at them. Each costs the Mac a picture of its window, every window's every
/// 6 s and the streamed one's every 2 s while it moves. A device whose person left Sill (kind 65 `DeviceTakes`, no picture)
/// shows no window list, and until 2026-12-30 the Mac went on taking them all for it: half a minute while Sill stays connected
/// in the background, and a whole call on the device's microphone.
///
/// They rest only while every connected device says so: one from before kind 65 never does, and is looked at. Back, the device
/// has the ones it had; those due are taken at once, and sent where they changed.
///
/// Pure: checked by `Tests/checks/thumbnails-rest`.
enum ThumbnailsRest {
    static func rest<ID: Hashable>(connected: some Collection<ID>, lookingAway: Set<ID>) -> Bool {
        !connected.isEmpty && connected.allSatisfy(lookingAway.contains)
    }
}
