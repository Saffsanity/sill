import CoreGraphics
import Foundation

/// Use When Open Flat: the iPhone Duo's laptop layout with the Duo open flat too (Noah, 2026-12-27: "Where's the option to use
/// the laptop layout in general, even when the phone isn't half folded?"). A switch of this device's own under Laptop Keyboard,
/// never sent, off unless turned on, and nothing without Laptop Keyboard (`on`).
///
/// With it on, the stream screen of a Duo that is open flat and held upright takes the posture of one half folded like a laptop
/// (`DuoPosture.asLaptop`), before any layout reads it. So there is no second layout: the picture's half, Sill's own keyboard and
/// the trackpad, the window bar and the key row, Full Screen, the touch controller's place, the tour's cards and the space the Mac
/// fits a Virtual Desktop to are the laptop pose's own, and bending the Duo or opening it moves none of them.
///
/// Two things go by the display itself (`DuoPosture.bentInfo`): what iOS reports of its own keyboard, which differs open flat and
/// half folded (DuoPane.glass), and Settings, which parts around a fold only where one is in the way, so that it does not come
/// apart under the finger that turns this on. The connect screen, before any stream, is as it was. Sideways and closed nothing changes.
///
/// Pure (Foundation, CoreGraphics, DuoPosture): Tests/checks/laptop-flat.
enum LaptopFlat {
    static let switchKey = "Sill.laptopKeyboardFlat"
    static let defaultOn = false

    /// Whether it acts: its own switch, and Laptop Keyboard's, under which it stands.
    static func on(laptopKeyboard: Bool, whenFlat: Bool) -> Bool { laptopKeyboard && whenFlat }

    enum Copy {
        /// Settings › Keyboard and Dictation › Keys, under Laptop Keyboard, while that is on.
        static let title = String(localized: "Use When Open Flat")
        static let footnote = String(localized: "Open your iPhone flat, hold it upright, and you get the same layout as when it’s folded like a laptop.")
        /// LaptopKeyboard.Copy's two lines under the switches that bring iOS's keyboard up, while this one is on too.
        static let textFields = String(localized: "When your iPhone is open and upright, Laptop Keyboard takes its place.")
        static let apps = String(localized: "With Laptop Keyboard on and your iPhone open and upright, it always waits for that tap.")
    }
}

extension DuoPosture {
    /// This posture, or with `on` (LaptopFlat.on) the laptop pose's where a screen of `size` is open flat, held upright and
    /// iOS says where its fold lies. Before `forLayout`: Full Screen takes the hinge away from this pose as from the real one.
    func asLaptop(_ on: Bool, in size: CGSize) -> DuoPosture {
        guard on, hinge == .fullyOpen, size.height > size.width, let fold, fold.width > fold.height else { return self }
        return DuoPosture(hinge: .partiallyOpen, fold: fold, openFlat: true)
    }

    /// `info(in:)` by the display itself: open flat no fold is in the way, however it is laid out.
    func bentInfo(in size: CGSize) -> FoldInfo { openFlat ? .known(nil) : info(in: size) }
}

/// The size of the picture's place, which the Mac fits a window or a Virtual Desktop to, by the layout that has it. A turn or a fold
/// swaps one layout of the stream screen for another, and the one on its way out may lay itself out once more and report after the
/// new one has: the laptop layout open flat, turned sideways, loses its fold as it leaves (2026-12-27: the Mac was told 653 × 420,
/// for a picture of 935 × 567). So each report is kept under its own layout, and only the one on screen counts.
struct PanelSizes<Layout: Hashable>: Equatable {
    /// The layout on screen; nil before the first.
    var showing: Layout? = nil
    private var sizes: [Layout: CGSize] = [:]

    mutating func report(_ size: CGSize, by layout: Layout) { sizes[layout] = size }

    /// Zero until the layout on screen has reported.
    var now: CGSize { showing.flatMap { sizes[$0] } ?? .zero }
}
