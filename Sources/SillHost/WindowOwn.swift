import CoreGraphics

/// Which of the windows Accessibility has for an app one window of the window server's is: the one a device's Close, Full
/// Screen or Minimize presses, a pick raises and makes key, and Sill moves or sizes.
///
/// Accessibility lists the windows of the desktops that show and the ones in the Dock; a device's list also has the ones on
/// a desktop that does not show. So a window's title or frame alone may be another window's: with the one asked for not
/// listed, its twin on the screen took its place, and Close closed that (found on 2026-12-30). Every window on a screen is
/// given its own first (WindowPairs), and only what is left may be one that is not. None is better than the wrong one: a
/// window on another desktop is then brought forward, where Accessibility lists it.
///
/// Pure (CoreGraphics' rectangles only): checked by `Tests/checks/window-own`.
enum WindowOwn {
    typealias Seen = WindowPairs.Seen

    /// The title alone says it, with nothing else asked of the app: `title` is one window's on the screen (`listed`: the
    /// titles of its app's there, its own too) and one's of Accessibility's (`windows`, their titles).
    static func byTitle(_ title: String, listed: [String], windows: [String]) -> Int? {
        guard !title.isEmpty, listed.filter({ $0 == title }).count == 1 else { return nil }
        let its = windows.indices.filter { windows[$0] == title }
        return its.count == 1 ? its[0] : nil
    }

    /// `listed[target]`, a window on the screen, among its app's there (front to back), by `windows`, Accessibility's in the
    /// same order: its own. One on the move, whose frame the two say differently: the only one left of its title. A layer of
    /// a window, or the window under one, listed twice where Accessibility has a single window: that.
    static func onScreen(_ target: Int, listed: [Seen], windows: [Seen]) -> Int? {
        let own = WindowPairs.match(listed, to: windows), its = listed[target]
        if let at = own[target] { return at }
        let taken = Set(own.compactMap { $0 })
        let titled = windows.indices.filter { !its.title.isEmpty && !taken.contains($0) && windows[$0].title == its.title }
        if titled.count == 1 { return titled[0] }
        let there = windows.indices.filter { WindowPairs.apart(its.frame, windows[$0].frame) != nil }
        return there.count == 1 ? there[0] : nil
    }

    /// `its`, a window on no screen and not in the Dock, among `windows`, Accessibility's without those in the Dock: what the
    /// windows on the screen (`listed`) leave: the only one of its title, unless one on the screen of that title is on the
    /// move and may be it; else the only one at its frame; else none.
    static func offScreen(_ its: Seen, listed: [Seen], windows: [Seen]) -> Int? {
        let own = WindowPairs.match(listed, to: windows), taken = Set(own.compactMap { $0 })
        let left = windows.indices.filter { !taken.contains($0) }
        let titled = left.filter { windows[$0].title == its.title }
        let unsure = zip(listed, own).contains { $0.title == its.title && $1 == nil }
        if titled.count == 1, !its.title.isEmpty, !unsure { return titled[0] }
        let there = (titled.isEmpty ? left : titled).filter { WindowPairs.apart(its.frame, windows[$0].frame) != nil }
        return there.count == 1 ? there[0] : nil
    }
}
