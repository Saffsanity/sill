/// What a device's input waits for while the streamed window's app comes to the front on the Mac (`raiseIfInteracting`): a
/// click for its app to be in front and its window to be the one under it; a key or text, which lands on no point, for its app
/// alone. On Sill's own display nothing covers the window, so there too the app alone says it.
///
/// Until 2026-12-30 a key was asked for the window under a point it does not have, which is never so: the first letter typed
/// into a window whose app was not in front waited out the whole `StreamCoordinator.activationTimeout`, every time, and was
/// counted as one whose app never came.
///
/// Pure: checked by `Tests/checks/forward-wait`.
enum ForwardWait {
    /// Whether the input may go. `front`: the app is the active one. `pointed`: the input lands on a point; `onTop`: the
    /// window under that point is the app's (asked only of one that does).
    static func over(front: Bool, staged: Bool, pointed: Bool, onTop: @autoclosure () -> Bool) -> Bool {
        front && (staged || !pointed || onTop())
    }
}
