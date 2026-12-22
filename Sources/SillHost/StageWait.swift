import Foundation

/// Sill's display for a picked window (the stage, Virtual Display) waits a little, empty, once the Desktop is picked: the
/// next window finds it there. Each display Sill makes or removes has macOS set every screen of the Mac anew, and one
/// person's monitor does not come back from such a change until it is unplugged (issue #333). In Noah's log, November and
/// December 2026, a display was made again 44 times after it had gone for the Desktop: 14 times within 10 s, 16 within 30.
/// So 10 s spares nearly all that waiting can, two changes each time, and the next picture comes about half a second
/// sooner.
///
/// It waits only while nothing speaks against an empty display being there (`waits`), asked as the window goes home and
/// again at each change of the lock and of this Mac's displays; else it goes at once, as it always did:
/// - the Desktop streams to a device: with nothing streaming, or nobody there, no window is about to be picked;
/// - this Mac is unlocked and its user is on the screen: a locked Mac keeps no display for a window, and off the console it
///   would join the other user's (LockPolicy);
/// - a screen of the Mac's own works: with none, this display would be the Mac's only one, where the Desktop's own belongs;
/// - Sill's Desktop display is neither there nor asked for: made beside this one, it would leave its number to the next
///   display Sill makes once this one has gone, and every window picked then would show it (DisplayNumbers);
/// - no other display has its number: a stream of that one could show this empty one;
/// - macOS did not make it the main display, as it can (#576): the menu bar and the Dock would stay on it, off the Desktop.
///
/// Pure; Tests/checks/stage-release.
enum StageWait {
    static let seconds: Double = 10

    struct Seen: Equatable {
        /// The Desktop is what streams, or is about to.
        var desktop = true
        var devices = 1
        /// This Mac is unlocked, its user on the screen (LockPolicy.Allowed.virtualDisplay).
        var allowed = true
        /// The screens of this Mac's own that work (HeadlessDesktopPolicy.realDisplays).
        var realScreens = 1
        /// Sill's Desktop display is there, or the Desktop is asked for on it (the Virtual Desktop's stop).
        var sillsDesktop = false
        /// Another display has its number (DisplayNumbers.sharing).
        var shares = false
        var isMain = false
    }

    static func waits(_ s: Seen) -> Bool {
        s.desktop && s.devices > 0 && s.allowed && s.realScreens > 0 && !s.sillsDesktop && !s.shares && !s.isMain
    }
}
