import CoreGraphics
import Foundation

/// Fill the Picture (HostConfig.fillPicture, on by default; issue #518, on conradwhitmore's pull request #385): a window
/// whose app will not make it as small as the device's picture is made wider or taller, to the smallest size of the
/// picture's own shape that holds the size the app insists on. The black bars beside it become more of the app; the text
/// keeps its size, since the picture was drawn at that scale with the bars too.
///
/// Notes on an iPhone upright, its picture 377×340 points: asked for that, it takes 709×340, its least width. Fitted to
/// the picture that covers half of it; at 709×639 it covers all of it, at the same text size.
///
/// One value is one placement of a window: what to ask it for next, from the size it had and the size it took each time.
/// It is asked for the picture's own size first, and nothing more is asked of an app that takes it, or that comes out
/// smaller (a window that cannot grow, System Settings' 740 points on an iPad, keeps its bars: filling the picture with it
/// would show less of it, larger). A size the app answered with, larger than the picture on a side, is its least there,
/// and the filled size round it is asked once, and once more if it did not come (an app still settling its last size).
///
/// A window that kept its size at the first ask is either at its smallest already or has not answered yet, and the two
/// look the same. So it is first asked for the filled size round the one it kept: an app that takes sizes takes that, and
/// then answers the picture's size with its real least, or takes it. One that keeps its size through both is asked for the
/// picture last, so an app that applies its sizes late still ends at the picture's, as it did before this.
///
/// At most five sizes for one placement, and for all but such a window two. Pure: Tests/checks/stage-fill, which plays it
/// against apps that answer at once, late, never, with a least size, a fixed side, a grid. VirtualStage.prepare asks a
/// staged window by it, and StreamCoordinator.fitToViewport one that stays on the Mac's own screen.
struct StageFill: Equatable {
    /// Two sizes this close, in points on each side, are the same: an app may land a point off what it was asked.
    static let tolerance: CGFloat = 2

    /// What the window is asked for.
    enum Ask: Equatable {
        /// The device's picture at its text scale.
        case picture
        /// The filled size round the size it kept: whether it takes sizes at all.
        case probe
        /// The picture's again, of an app that took the probe or answered it.
        case again
        /// The filled size round the app's least.
        case filled
        /// The filled size once more.
        case retry
        /// The picture's, the last word to an app that has answered nothing.
        case last
    }

    /// The picture's size in Mac points, as the window is asked for it.
    let picture: CGSize
    private(set) var ask = Ask.picture
    /// The size the window is asked for now.
    private(set) var asked: CGSize

    init(picture: CGSize) {
        self.picture = picture
        asked = picture
    }

    /// The window had `had` when it was asked for `asked`, and `took` is its size since. What to ask it for next; nil: it
    /// stays as it is. `most`: the largest size there is room for, and `probe` the largest a probe may ask (a display is
    /// never made again for one).
    mutating func next(had: CGSize, took: CGSize, most: CGSize, probe: CGSize) -> CGSize? {
        let kept = Self.same(had, took)
        switch ask {
        case .picture, .again:
            if !kept { return Self.size(picture: picture, holding: took, most: most).map { go(.filled, $0) } }
            guard ask == .picture else { return nil }                 // it kept the probe's size, the picture's shape already
            return Self.size(picture: picture, holding: took, most: probe).map { go(.probe, $0) }
        case .probe:
            return kept ? go(.last, picture) : go(.again, picture)
        case .filled:
            return kept && !Self.same(took, asked) ? go(.retry, asked) : nil
        case .retry, .last:
            return nil
        }
    }

    private mutating func go(_ ask: Ask, _ size: CGSize) -> CGSize {
        self.ask = ask
        asked = size
        return size
    }

    /// Whether a window that kept its size deserves a longer look before the next ask: only at the first, when the next
    /// would be the probe. A size on its way then counts as the answer it is.
    func looksAgain(had: CGSize, took: CGSize, probe: CGSize) -> Bool {
        ask == .picture && Self.same(had, took) && Self.size(picture: picture, holding: took, most: probe) != nil
    }

    /// The filled size for a window that will be no smaller than `window`: the smallest of `picture`'s shape that holds it
    /// (VirtualDisplaySize.aspectSize, #385's). Nil when there is nothing to ask: the window is no larger than the picture
    /// on either side, it has the picture's shape already, or `most` has no room for it.
    static func size(picture: CGSize, holding window: CGSize, most: CGSize) -> CGSize? {
        guard window.width > picture.width + tolerance || window.height > picture.height + tolerance,
              let filled = VirtualDisplaySize.aspectSize(wanted: picture, accepted: window),
              filled.width <= most.width, filled.height <= most.height, !same(filled, window) else { return nil }
        return filled
    }

    static func same(_ a: CGSize, _ b: CGSize) -> Bool {
        abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }

    // MARK: Room for it

    /// The least size most apps insist on is within this: Chrome's 500×375, Notes' 709 wide, a terminal's 720×522.
    static let commonLeast = CGSize(width: 800, height: 600)

    /// The room Sill's display leaves for the filled size when it is made, so that asking for it seldom means making the
    /// display again: the filled size round the common least, or round the window's own size where that is smaller (an
    /// app's least is never more than what it shows). Nil when that needs no more than the picture.
    static func room(picture: CGSize, window: CGSize) -> CGSize? {
        size(picture: picture, holding: CGSize(width: min(window.width, commonLeast.width), height: min(window.height, commonLeast.height)),
             most: CGSize(width: VirtualDisplaySize.maxSide, height: VirtualDisplaySize.maxSide))
    }

    // MARK: An app that does not keep the size

    /// Whether a window of `size` fills `picture` by being larger than it, in its shape: the filled size, or one the app
    /// came to by itself.
    static func fills(_ size: CGSize, picture: CGSize) -> Bool {
        guard size.width > picture.width + tolerance || size.height > picture.height + tolerance,
              let shape = VirtualDisplaySize.aspectSize(wanted: picture, accepted: size) else { return false }
        return same(shape, size)
    }

    /// An app may take the filled size and soon size its window itself again. The stream restarts for a window that
    /// changed its size (StreamCoordinator.windowsChanged), and would fill it, lose it and restart every two seconds. So a
    /// window that lost the filled size within `soon` seconds of getting it, `most` times running, is left at the size it
    /// takes for the picture until another picture (a turn, a text size), another window or a pick. A change later than
    /// that (a sidebar shown, a corner dragged) is a person's or the app's own, and the window is filled again.
    struct Hold: Equatable {
        static let soon: Double = 5
        static let most = 2

        private var window: UInt32?
        private var picture = CGSize.zero
        /// The filled size it was left at, and since when; nil when it was left at a size that does not fill.
        private var left: CGSize?
        private var since: Double = 0
        private var lost = 0
        /// The last `fills` is the one that gave up, for the log's one line.
        private(set) var gaveUp = false

        /// Whether to fill `window`, at `size` now, for `picture`.
        mutating func fills(_ window: UInt32, picture: CGSize, size: CGSize, now: Double) -> Bool {
            gaveUp = false
            guard window == self.window, StageFill.same(picture, self.picture) else { return true }
            if let left, !StageFill.same(left, size) {
                lost = now - since < Self.soon ? lost + 1 : 0
                gaveUp = lost == Self.most
                self.left = nil
            }
            return lost < Self.most
        }

        /// The window was placed for `picture` and is at `size`.
        mutating func placed(_ window: UInt32, picture: CGSize, size: CGSize, now: Double) {
            if window != self.window || !StageFill.same(picture, self.picture) { self = Hold() }
            let filled = StageFill.fills(size, picture: picture) ? size : nil
            // A restart that found it where it was: held since then, not since now.
            if filled == nil || left == nil || !StageFill.same(left!, filled!) { since = now }
            self.window = window
            self.picture = picture
            left = filled
        }
    }

    // MARK: Words

    /// The log's line as a window is asked for a filled size.
    static func line(app: String, least: String, filled: String, picture: String) -> String {
        "Fill the Picture: \(app) is at least \(least) pt for a picture of \(picture); asking for \(filled)."
    }

    /// The log's line for a window that does not keep it (Hold).
    static func lostLine(app: String) -> String {
        "Fill the Picture: \(app) does not keep the size it is given, so its window stays at the one it takes."
    }
}
