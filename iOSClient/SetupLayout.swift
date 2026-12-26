import CoreGraphics

/// Where the first-time setup's page goes on each screen (SetupPolicy; the mockup of 2026-12-26), measured from the screen's own
/// top-leading corner, its safe area counted in (`safe`), so right to left mirrors it. Pure, checked by Tests/checks/setup.
struct SetupLayout: Equatable {
    enum Kind: String, CaseIterable, Equatable {
        /// An iPhone held upright, and any narrow window: the picture takes the room the words leave.
        case phone
        /// The iPhone Duo's cover upright: the same, clear of the camera's column at the top.
        case cover
        /// Wider than tall: the picture on the left page, the question on the right one, round the open Duo's fold.
        case book
        /// Upright and wide: the picture over the middle, the question under it. In the laptop pose the fold is the middle and nothing
        /// crosses it; flat, a longer question starts higher and the picture gives way (`split`).
        case tall
        /// An iPhone on its side, and the Duo's cover: two columns, the choices' names alone.
        case side
    }

    struct Safe: Equatable {
        var top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0
    }

    let size: CGSize
    let kind: Kind
    /// The device the pictures draw: this one, as it is held.
    let device: SetupDevice
    /// Back and the progress mark.
    let top: CGRect
    /// The picture's own page; nil where it shares the column (`phone`, `cover`, `tall` flat).
    let picture: CGRect?
    /// The question, the choices and the buttons; the picture over them where it shares it.
    let column: CGRect
    /// What the picture keeps from the column's two sides (the cover: the camera's column).
    var pictureLeading: CGFloat = 0
    var pictureTrailing: CGFloat = 0
    /// How far down the column the words start at the least (the cover: under the pill iOS draws).
    var wordsFrom: CGFloat = 0
    /// Flat and `tall`: where in the column the question's half begins, which it keeps to while it fits there, in its middle; and how
    /// far the picture reaches past the column's sides.
    var split: CGFloat? = nil
    var pictureOver: CGFloat = 0
    /// Not Now beside the large button, not under it.
    let beside: Bool
    /// A short screen: tighter.
    let short: Bool

    static let narrow: CGFloat = 600
    static let low: CGFloat = 560
    static let shortUnder: CGFloat = 760
    /// The row of Back and the progress mark, and what follows it.
    static let topHeight: CGFloat = 44
    /// The camera's pill on the cover ends here (measured: 163), and what its column takes of the picture.
    static let pillEnd: CGFloat = 170
    /// The picture is left out rather than smaller than this.
    static let leastPicture: CGFloat = 64

    /// `fold`: what the Duo's fold takes of the screen, in the way or not; nil without one. `pad`: an iPad, held sideways with
    /// `padSideways` (a window of its screen does not say).
    init(size: CGSize, safe: Safe, pose: DuoPosture.Pose = .unknown, fold: CGRect? = nil, pad: Bool = false, padSideways: Bool = false) {
        self.size = size
        device = SetupDevice.of(size: size, safe: safe, pose: pose, pad: pad, padSideways: padSideways)
        let w = size.width, h = size.height
        switch pose {
        case .closedUpright: kind = .cover
        case .closedSide: kind = .side
        case .book, .flatLandscape: kind = .book
        case .laptop, .flatPortrait: kind = .tall
        case .unknown:
            if w > h { kind = w < Self.narrow ? .phone : h < Self.low ? .side : .book } else { kind = w < Self.narrow ? .phone : .tall }
        }
        short = (kind == .phone || kind == .cover) && h < Self.shortUnder
        beside = short || kind == .tall || kind == .side
        switch kind {
        case .phone, .cover:
            let cover = kind == .cover
            let y = max(cover ? 20 : 12, safe.top), left = cover ? 24 : max(24, safe.leading + 8), right = cover ? 24 : max(24, safe.trailing + 8)
            let bottom = cover ? 22 : safe.bottom > 0 ? max(14, safe.bottom - 4) : 20
            // The camera's column is at one side: the row and the picture keep out of it.
            let atLeading = cover && safe.leading > safe.trailing
            let column84 = cover ? max(safe.leading, safe.trailing) : 0
            top = CGRect(x: 14 + (atLeading ? column84 : 0), y: y, width: w - 28 - column84, height: Self.topHeight)
            picture = nil
            column = CGRect(x: left, y: y + 46, width: max(0, w - left - right), height: max(0, h - y - 46 - bottom))
            if cover {
                pictureLeading = atLeading ? 74 : 0
                pictureTrailing = atLeading ? 0 : 74
                wordsFrom = max(0, Self.pillEnd + 6 - column.minY)
            }
        case .book:
            let middle = fold.map(\.midX) ?? w / 2, y = max(24, safe.top)
            top = CGRect(x: middle + 22, y: y, width: w - max(42, safe.trailing + 8) - middle - 22, height: Self.topHeight)
            let left = max(46, safe.leading + 8)
            picture = CGRect(x: left, y: max(46, safe.top + 8), width: middle - 26 - left, height: h - max(46, safe.top + 8) - 46)
            column = CGRect(x: middle + 30, y: y + 54, width: w - max(50, safe.trailing + 8) - middle - 30, height: h - y - 54 - 30)
        case .side:
            let middle = w / 2, y = max(10, safe.top), left = max(64, safe.leading + 4), right = max(60, safe.trailing + 8)
            top = CGRect(x: middle + 12, y: y, width: w - max(54, safe.trailing + 2) - middle - 12, height: Self.topHeight)
            picture = CGRect(x: left, y: 20, width: middle - 10 - left, height: h - 40)
            column = CGRect(x: middle + 20, y: y + 46, width: w - right - middle - 20, height: h - y - 46 - 16)
        case .tall:
            let middle = fold.map(\.midY) ?? h / 2, y = max(24, safe.top), left = max(48, w / 2 - 280)
            top = CGRect(x: 14, y: y, width: w - 28, height: Self.topHeight)
            if pose == .laptop {
                picture = CGRect(x: 48, y: y + 56, width: w - 96, height: middle - 24 - y - 56)
                column = CGRect(x: left, y: middle + 28, width: w - 2 * left, height: h - middle - 28 - 34)
            } else {
                picture = nil
                column = CGRect(x: left, y: y + 56, width: w - 2 * left, height: h - y - 56 - 34)
                split = middle + 28 - column.minY
                pictureOver = left - 48
            }
        }
    }

    // MARK: Sizes

    /// How far past the column's sides what scrolls still shows: the cards' rings and the picture's light, and on a wide screen that
    /// stands the picture itself, which reaches past the column (an iPad's; the 13-inch one's by 188 points).
    var spills: CGFloat { 60 + pictureOver }

    var titleSize: CGFloat {
        switch kind {
        case .phone, .cover: return short ? 30 : 34
        case .book: return 38
        case .tall: return 36
        case .side: return 25
        }
    }
    /// The large button's height, and Not Now's beside it.
    var buttonHeight: CGFloat { kind == .side ? 44 : 54 }
    /// A choice's sentence under its name; else its name alone (the line under the choices says more).
    var sentences: Bool { kind != .side }
    /// The icons to a row: four, or six in two rows where the page is wide and low (never smaller than a fingertip).
    var iconsAcross: Int { (kind == .tall || kind == .side || size.width > size.height && kind == .phone) && column.width >= 320 ? 6 : 4 }

    /// The two buttons' room at the column's foot, one under the other (`stacked`: always with the largest text) or side by side. It
    /// is kept whatever the page holds: nothing is cut off at the bottom (Noah, 2026-12-26), the words scroll above it.
    func foot(stacked: Bool) -> CGFloat { stacked ? buttonHeight + 44 : buttonHeight }
    static let footGap: CGFloat = 10
    /// What the words, and the picture over them, have to show themselves in.
    func room(stacked: Bool) -> CGFloat { column.height - foot(stacked: stacked) - Self.footGap }

    /// How tall the picture is in the column it shares, `room` tall, over words `words` tall: what they leave it, or none
    /// where that is under `leastPicture` (Larger Text), the page then scrolling under the buttons.
    static func pictureHeight(room: CGFloat, words: CGFloat) -> CGFloat {
        let left = room - words
        return left >= leastPicture ? left : 0
    }

    /// Between the picture and the words where they part at the middle.
    static let splitGap: CGFloat = 52
    /// Where the picture ends and the words begin in a column `room` tall they share, the words `words` tall: with a `split` in the
    /// middle of their half while they fit it, the picture filling its own; else as low as they go, the picture what is above them.
    static func parts(room: CGFloat, words: CGFloat, split: CGFloat?) -> (picture: CGFloat, words: CGFloat) {
        guard let split else { let p = pictureHeight(room: room, words: words); return (p, p) }
        if words <= room - split { return (max(0, split - splitGap), split + (room - split - words) / 2) }
        let y = max(0, room - words), picture = y - splitGap / 2
        return (picture >= leastPicture ? picture : 0, y)
    }

    // MARK: Without scrolling

    /// How much a page says at once, the first that fits its room (Noah, 2026-12-26: nobody "should … have to scroll"): as drawn; the same
    /// in smaller steps; the choices' names, the picked one's sentence in the line under them; that line gone. With text larger
    /// than standard a page keeps its sentences and scrolls instead (`scrolls`).
    enum Fit: CaseIterable {
        case full, snug, brief, least
        static let scrolls: [Fit] = [.full, .snug]
        /// The title's part of its size.
        var title: CGFloat { self == .full ? 1 : self == .least ? 0.72 : 0.84 }
        var tight: Bool { self != .full }
        /// Each choice's sentence under its name.
        var sentences: Bool { self == .full || self == .snug }
        var note: Bool { self != .least }
    }
}
