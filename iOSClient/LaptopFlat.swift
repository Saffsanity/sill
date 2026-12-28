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

/// Laptop Keyboard on a screen without a fold (Noah, 2026-12-28: "the laptop keyboard flat should work on any device that's duo-sized
/// or larger. So that would mean the iPad mini, that would mean an 11 or 13-inch iPad"). The rule: **a screen held upright that is
/// at least the iPhone Duo's inner one, 669 × 951 points, has the laptop layout.** Under that, the lower half does not hold keys of
/// the Duo's size over a trackpad of the Duo's: a slim window of an iPad's, and every iPhone, stay as they were, and so does every
/// screen on its side. It is the window that counts, so it changes as the person resizes it.
///
/// An iPad does not fold, so there is no Use When Open Flat there and nothing pretends that it folds: `DuoPosture` stays unknown, and
/// Full Screen, the tour, iOS's keyboard and the status bar are the iPad's own. Only the stream screen's upright half is told where a
/// crease would be (`place`), and lays Sill's keyboard out under it as under the Duo's.
enum LaptopScreen {
    /// The Duo's inner screen, held upright.
    static let least = CGSize(width: 669, height: 951)
    /// As much room as the Duo's fold takes: where its controls are, or nothing.
    static let crease: CGFloat = 40

    static func holds(_ size: CGSize) -> Bool { size.height > size.width && size.width >= least.width && size.height >= least.height }

    /// What lies between the picture and Sill's keyboard on a screen of `size`: the fold the Duo says is in the way (`fold`), or,
    /// where no device says anything of a fold, the same room under the picture, which keeps the half it has without this. Nil: no
    /// laptop layout here.
    static func place(_ size: CGSize, fold: FoldInfo) -> CGRect? {
        guard case .inferred = fold else { return fold.horizontalBand }
        guard holds(size) else { return nil }
        return CGRect(x: 0, y: (size.height / 2).rounded(), width: size.width, height: crease)
    }

    /// Whether Settings has Laptop Keyboard: on the Duo (`foldable`) and every iPad. Not where the iPad app runs on a Mac, which
    /// always has a keyboard of its own, so Sill's would never show.
    static func offered(foldable: Bool, iPad: Bool, onAMac: Bool) -> Bool { foldable || (iPad && !onAMac) }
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
