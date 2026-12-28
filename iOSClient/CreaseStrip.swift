import CoreGraphics
import Foundation
import StreamProtocol

/// Controls in the Crease (Noah, 2026-12-27: "the app switcher, the apps button, the camera controls, the microphone controls,
/// and the other key controls like menu and settings ... as small icons in the crease. So sort of like how a touch bar works"):
/// one strip of icons across the bend while Laptop Keyboard shows in the iPhone Duo's laptop pose, where the window bar and
/// the key row are hidden under the keys. Place D of the approved mockup, and since his first try that day ("You do have a
/// little vertical space between the bar and the desktop though"; "B for the space") as tall as the space over it, from the
/// picture to where it always ended, with icons 1.35 times as large.
///
/// - **When.** Exactly while Laptop Keyboard shows, with its own switch on (`shows`), on unless turned off. Off, that keyboard
///   is as it is without it.
/// - **What.** Apps, the open windows as their apps' icons, Menus while the Mac sent some, Aa where the bar has it (AaButton),
///   Desktop, Stop while recording, the key row's toggles the Mac takes (Mic, Camera), Settings (`Layout`).
/// - **A miss does nothing.** Everything from the picture's pane to the keys is the strip's (`Place.touch`), so a finger there
///   never reaches the picture, the keyboard or the trackpad; the room between two groups of icons is nobody's (`Layout.target`).
///   In November a row of caps in the crease was hard to hit on a real Duo and a miss clicked the Mac (#215).
/// - **Its place is one line** (`Place`): it is told where the line is that it lies across and where the picture ends, and knows
///   nothing of a fold. For the tries on a real Duo it can be moved, and its icons on it (`Trial`).
///
/// Pure (Foundation, CoreGraphics, StreamProtocol, LaptopKeyboard and PhoneKeyRow), checked in Tests/checks/crease-strip;
/// CreaseStripFace.swift draws it and CreaseStripView.swift hears the fingers.
enum CreaseStrip {
    /// Controls in the Crease (Settings › Keyboard and Dictation, under Laptop Keyboard), this device's own, never sent.
    static let switchKey = "Sill.creaseStrip"
    static let defaultOn = true

    static func shows(switchOn: Bool, keyboard: LaptopKeyboard.Situation) -> Bool { switchOn && keyboard.shows }

    // MARK: Where it is

    /// The strip moved for a try on a real Duo: `-Sill.creaseStripTrial down4,low8`, read once at launch and kept for the
    /// launches after it (`drawn` takes it back). Nothing in Settings says so. Words, since a launch argument that begins with a
    /// minus sign is read as another argument's name.
    struct Trial: Equatable {
        static let key = "Sill.creaseStripTrial"
        /// How much lower than drawn its foot is, and the keys with it (up is less than nothing): its top stays by the picture.
        var shift: CGFloat = 0
        /// How tall at most, from its foot up: less leaves room under the picture. Nil: all there is.
        var height: CGFloat?
        /// How much lower than its middle the icons are on it, as far as they stay on it.
        var low: CGFloat = 0
        static let shifts: ClosedRange<CGFloat> = -8...12
        static let heights: ClosedRange<CGFloat> = 40...70
        static let lows: ClosedRange<CGFloat> = 0...10

        init() {}
        init(_ text: String?) {
            for word in (text ?? "").lowercased().split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                func points(_ name: String) -> CGFloat? {
                    guard word.hasPrefix(name), let n = Double(word.dropFirst(name.count)), n.isFinite, n >= 0 else { return nil }
                    return CGFloat(n)
                }
                if let n = points("up") { shift = max(-n, Self.shifts.lowerBound) }
                if let n = points("down") { shift = min(n, Self.shifts.upperBound) }
                if let n = points("tall") { height = min(max(n, Self.heights.lowerBound), Self.heights.upperBound) }
                if let n = points("low") { low = min(n, Self.lows.upperBound) }
            }
        }
    }

    /// From the bend down to the strip's foot, how tall it is, from it to the keys. Its height is a number, not whatever is free:
    /// on the half folded Duo it is the whole space (the picture's pane ends 28.5 over the bend, whatever is in it: a window of
    /// another shape leaves its bars inside the pane), and nowhere else would it grow without end.
    static let foot: CGFloat = 33.5
    static let height: CGFloat = 58
    static let toKeys: CGFloat = 5
    /// What it leaves under the picture's pane, always: where the pane comes lower, the strip is shorter.
    static let toPicture: CGFloat = 4
    static let radius: CGFloat = 12

    /// Where the strip is on a screen, and what is its for a finger.
    struct Place: Equatable {
        /// As it is drawn.
        let strip: CGRect
        /// All that hears a finger: from the picture's pane to half way to the keys, across the whole screen.
        let touch: CGRect
        /// Where the keyboard under it begins.
        let keysTop: CGFloat
        /// How much lower than the strip's middle its icons are.
        let low: CGFloat

        /// `line`: what it lies across (the middle of the fold); `sides`: the board's own; `pictureFoot`: the pane's edge.
        init(line: CGFloat, width: CGFloat, sides: CGFloat, pictureFoot: CGFloat, trial: Trial = Trial()) {
            let foot = line + CreaseStrip.foot + trial.shift
            let over = max(pictureFoot + CreaseStrip.toPicture, line + CreaseStrip.foot - CreaseStrip.height, foot - (trial.height ?? .infinity))
            strip = CGRect(x: sides, y: over, width: max(0, width - 2 * sides), height: max(0, foot - over))
            keysTop = foot + CreaseStrip.toKeys
            low = max(0, min(trial.low, (strip.height - CreaseStrip.mark) / 2 - 1))
            let top = min(pictureFoot, strip.minY)
            touch = CGRect(x: 0, y: top, width: width, height: strip.maxY + CreaseStrip.toKeys / 2 - top)
        }
    }

    // MARK: What is on it

    enum Item: Hashable { case apps, menus, textSize, desktop, stop, toggle(PhoneKeyRow.Toggle), settings }

    /// What it has now.
    struct Contents: Equatable {
        /// The Mac sent menus; the bar has Aa (AaButton.inBar); a recording is on.
        var menus = false
        var textSize = true
        var recording = false
        /// The key row's (ShareKeys.shown), in its order.
        var toggles: [PhoneKeyRow.Toggle] = []

        /// Its groups between the windows and Settings. Flip has no icon: it is in Camera's hold.
        var groups: [[Item]] {
            [(menus ? [.menus] : []) + (textSize ? [.textSize] : []) + [.desktop], recording ? [.stop] : [],
             toggles.filter { $0 != .flip }.map(Item.toggle)].filter { !$0.isEmpty }
        }
    }

    /// An icon's width for a finger: the most, and Apple's least. Between them it is what leaves the windows room for `seen` of
    /// theirs (`Layout.slot`): three, and half of a fourth, which says that they slide.
    static let slots: ClosedRange<CGFloat> = 44...56
    static let seen: CGFloat = 3.5
    /// Between two groups; a window's icon as drawn; how tall the ground of a lit icon is.
    static let gap: CGFloat = 12
    static let icon: CGFloat = 32
    static let mark: CGFloat = 36
    /// Where the windows go on past the strip's room they fade over this much, and the last one stops short of it.
    static let fade: CGFloat = 26

    /// An icon and its leading edge on the strip.
    struct Icon: Hashable {
        let item: Item
        let x: CGFloat
    }

    /// The icons across a strip `width` wide: Apps at its leading end, Settings at its trailing one, the others before that, and
    /// the windows in all that is left.
    struct Layout: Equatable {
        let width: CGFloat
        /// Each icon's width for a finger, a window's too: what is on the strip decides it, never how many windows are open, so
        /// that no icon moves as a window opens or closes.
        let slot: CGFloat
        /// In order, from the leading end.
        let icons: [Icon]
        /// The windows' room.
        let windows: ClosedRange<CGFloat>
        /// The lines between the groups.
        let lines: [CGFloat]

        init(width: CGFloat, _ contents: Contents) {
            self.width = width
            let groups = contents.groups, count = 2 + groups.reduce(0) { $0 + $1.count }
            let each = (width - CGFloat(groups.count + 2) * CreaseStrip.gap) / (CGFloat(count) + CreaseStrip.seen)
            let slot = min(max(each.rounded(.down), CreaseStrip.slots.lowerBound), CreaseStrip.slots.upperBound)
            self.slot = slot
            var icons: [Icon] = [], lines: [CGFloat] = []
            var x = width - slot
            icons.append(Icon(item: .settings, x: x))
            for group in groups.reversed() {
                x -= CreaseStrip.gap
                lines.append(x + CreaseStrip.gap / 2)
                for item in group.reversed() {
                    x -= slot
                    icons.append(Icon(item: item, x: x))
                }
            }
            let first = slot + CreaseStrip.gap
            lines.append(x - CreaseStrip.gap / 2)
            lines.append(first - CreaseStrip.gap / 2)
            icons.append(Icon(item: .apps, x: 0))
            self.icons = icons.reversed()
            self.lines = lines.reversed()
            windows = first...max(first, x - CreaseStrip.gap)
        }

        func x(_ item: Item) -> CGFloat? { icons.first { $0.item == item }?.x }

        /// What of the strip is `item`'s for a finger: its own slot, and at the two ends the screen's side too.
        func cell(_ item: Item, side: CGFloat) -> ClosedRange<CGFloat>? {
            x(item).map { ($0 == 0 ? -side : $0)...($0 + slot + ($0 + slot >= width ? side : 0)) }
        }

        /// How far `count` windows' icons can slide: nothing while they fit.
        func slides(_ count: Int) -> CGFloat {
            let more = CGFloat(count) * slot - (windows.upperBound - windows.lowerBound)
            return more > 0 ? more + CreaseStrip.fade : 0
        }

        enum Target: Equatable { case item(Item), window(Int), nothing }

        /// What a finger at `x` is for, anywhere in the strip's touch room, the windows slid by `slid`: an icon, or nothing.
        func target(at x: CGFloat, side: CGFloat, windows count: Int, slid: CGFloat = 0) -> Target {
            if let icon = icons.first(where: { cell($0.item, side: side)?.contains(x) == true }) { return .item(icon.item) }
            guard x >= windows.lowerBound, x < windows.upperBound else { return .nothing }
            let index = Int(((x - windows.lowerBound + slid) / slot).rounded(.down))
            return (0..<count).contains(index) ? .window(index) : .nothing
        }
    }

    // MARK: A window's hold

    /// The window under a finger that has slid `dx` since it was held on the one at `index`: its card changes to that one's.
    static func slid(from index: Int, by dx: CGFloat, count: Int, slot: CGFloat) -> Int {
        min(max(index + Int((dx / slot).rounded()), 0), max(count - 1, 0))
    }

    /// The card of a held window: its picture and names over the three lights, above the bend, where the finger does not cover it.
    static let card = CGSize(width: 214, height: 153)

    /// Its place on the screen, over the icon at `x` (its middle), with its foot just inside the picture's pane.
    static func card(over x: CGFloat, width: CGFloat, pictureFoot: CGFloat) -> CGRect {
        let left = min(max(x - card.width / 2, 14), max(14, width - 14 - card.width))
        return CGRect(x: left, y: pictureFoot - 5 - card.height, width: card.width, height: card.height)
    }

    // MARK: Aa

    /// Aa's ruler along the strip while a finger is on it: the bar's, longer (TextScaleControl), between Apps and Settings.
    /// What Aa is set to now is under the finger as it lands on Aa, or beside it where the rest would not fit on that side, and
    /// the knob goes with the finger from there.
    struct Ruler: Equatable {
        let detents: [Double]
        /// Where it stood as the finger landed, and that place's middle on the strip.
        let from: Double
        let anchor: CGFloat
        /// Points from one detent to the next, and how far a finger goes for one, to the right and to the left: as far, but where
        /// the screen ends sooner.
        let step: CGFloat
        let right: CGFloat
        let left: CGFloat

        /// The longest step, the one it makes room for, a detent's number to its sides, and a finger's to the screen's edge.
        static let most: CGFloat = 76
        static let wish: CGFloat = 60
        static let label: CGFloat = 18
        static let edge: CGFloat = 8

        init(_ layout: Layout, side: CGFloat, from position: Double, offered: Bool) {
            let detents = TextScale.detents(offered: offered)
            self.detents = detents
            from = position
            let finger = (layout.x(.textSize) ?? 0) + layout.slot / 2
            let before = CGFloat((position - detents[0]) / 0.25), after = CGFloat((detents[detents.count - 1] - position) / 0.25)
            let start = layout.windows.lowerBound + Self.label
            let end = (layout.x(.settings) ?? layout.width) - CreaseStrip.gap - Self.label
            let anchor = max(start + before * Self.wish, min(finger, end - after * Self.wish))
            self.anchor = anchor
            func each(_ room: CGFloat, _ count: CGFloat, _ most: CGFloat) -> CGFloat { count > 0 ? max(1, min(most, room / count)) : most }
            let step = min(each(anchor - start, before, Self.most), each(end - anchor, after, Self.most))
            self.step = step
            right = each(layout.width + side - Self.edge - finger, after, step)
            left = each(finger + side - Self.edge, before, step)
        }

        func x(_ value: Double) -> CGFloat { anchor + CGFloat((value - from) / 0.25) * step }
        /// The detent for a finger that has gone `dx` since it landed.
        func value(_ dx: CGFloat, offered: Bool) -> Double {
            TextScale.snap(from + Double(dx / (dx < 0 ? left : right)) * 0.25, offered: offered)
        }
    }

    // MARK: The words

    enum Copy {
        /// Settings › Keyboard and Dictation, under Laptop Keyboard.
        static let title = String(localized: "Controls in the Crease")
        static let footnote = String(localized: "Puts your apps, open windows, menus, mic, camera, and settings right in the crease, so you don’t have to put the keyboard away to get to them.")
        /// On an iPad, which has no crease: the strip is between the picture and the keys all the same.
        static let titleIPad = String(localized: "Controls Above the Keys")
        static let footnoteIPad = String(localized: "Puts your apps, open windows, menus, mic, camera, and settings right above the keys, so you don’t have to put the keyboard away to get to them.")
        /// An icon's name, large, for a finger held on it at the accessibility text sizes: the bar's and the key row's own words.
        static func word(_ item: Item) -> String {
            switch item {
            case .apps: return String(localized: "Apps")
            case .menus: return String(localized: "Menus")
            case .textSize: return String(localized: "Text size")
            case .desktop: return String(localized: "Desktop")
            case .stop: return String(localized: "Stop")
            case .toggle(let toggle): return PhoneKeyRow.Copy.word(toggle)
            case .settings: return String(localized: "Settings")
            }
        }
    }
}
