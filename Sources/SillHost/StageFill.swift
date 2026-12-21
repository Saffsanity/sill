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
/// look the same. So it is asked for the filled size round the one it kept, to find out: an app that takes sizes takes
/// that, and then answers the picture's size with its real least, or takes it. One that keeps its size through both is
/// asked for the picture last, so an app that applies its sizes late ends at what it takes for the picture, as before
/// this; the stream's restart for that late size then takes it for the answer it is (`init(picture:after:at:found:room:)`).
/// Only a size no larger than the window was, or than the picture, is an answer to the picture's size (`answered`): the
/// other asks only enlarge, and a late one of theirs is never taken for a least.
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
        /// The filled size round the size it kept, or as much of it as fits: whether it takes sizes at all.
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

    /// The window is placed again for the same picture: its last placement left it `at` that size, asked for `left` last, and
    /// it is `found` at this one. One that had not answered the picture's size then has since: that is what it takes for
    /// it, and the filled size round it is asked at once, where `room` holds it. One that was asked for the filled size and
    /// has come to fill the picture since is where it should be. Any other starts at the picture's size.
    init(picture: CGSize, after left: Ask?, at: CGSize, found: CGSize, room: CGSize) {
        self.init(picture: picture)
        switch left {
        case .last, .again:
            if !Self.same(at, picture), Self.answered(picture: picture, had: at, took: found),
               let size = Self.size(picture: picture, holding: found, most: room) { _ = go(.filled, size) }
        case .filled, .retry:
            if Self.fills(found, picture: picture) { _ = go(.filled, found) }
        case .picture, .probe, nil:
            break
        }
    }

    /// The window had `had` when it was asked for `asked`, and `took` is its size since. What to ask it for next; nil: it
    /// stays as it is. `most`: the largest size there is room for, and `probe` the largest a probe may ask (a display is
    /// never made again for one).
    mutating func next(had: CGSize, took: CGSize, most: CGSize, probe: CGSize) -> CGSize? {
        let kept = Self.same(had, took), answered = Self.answered(picture: picture, had: had, took: took)
        switch ask {
        case .picture, .again, .last:
            if answered { return Self.size(picture: picture, holding: took, most: most).map { go(.filled, $0) } }
            guard ask == .picture, kept else { return nil }
            return Self.probe(picture: picture, kept: took, room: probe).map { go(.probe, $0) }
        case .probe:
            if kept { return go(.last, picture) }
            // Smaller, of a probe that only enlarges: the picture's size, answered late. The probe is still on its way, so
            // another ask is the last word.
            if answered { return Self.size(picture: picture, holding: took, most: most).map { go(.filled, $0) } ?? go(.last, picture) }
            return go(.again, picture)
        case .filled:
            return kept && !Self.same(took, asked) ? go(.retry, asked) : nil
        case .retry:
            return nil
        }
    }

    /// Whether a window that had `had` and came to `took` answered the picture's size: it changed, and is on neither side
    /// larger than it was or than the picture.
    static func answered(picture: CGSize, had: CGSize, took: CGSize) -> Bool {
        !same(had, took) && took.width <= max(had.width, picture.width) + tolerance && took.height <= max(had.height, picture.height) + tolerance
    }

    private mutating func go(_ ask: Ask, _ size: CGSize) -> CGSize {
        self.ask = ask
        asked = size
        return size
    }

    /// Whether a window that kept its size deserves a longer look before the next ask: only at the first, when the next
    /// would be the probe. A size on its way then counts as the answer it is.
    func looksAgain(had: CGSize, took: CGSize, probe: CGSize) -> Bool {
        ask == .picture && Self.same(had, took) && Self.probe(picture: picture, kept: took, room: probe) != nil
    }

    /// What a window that kept `kept` is asked for to find out whether it takes sizes: the filled size round it, or as much
    /// of that as `room` holds; a little more than it has where that is nothing. Nil when there is nothing to fill, or no
    /// room for any other size.
    static func probe(picture: CGSize, kept: CGSize, room: CGSize) -> CGSize? {
        guard let filled = size(picture: picture, holding: kept, most: CGSize(width: CGFloat.infinity, height: CGFloat.infinity)) else { return nil }
        for size in [filled, CGSize(width: kept.width + slack, height: kept.height + slack)] {
            let held = CGSize(width: min(size.width, max(room.width, kept.width)), height: min(size.height, max(room.height, kept.height)))
            if !same(held, kept) { return held }
        }
        return nil
    }

    /// The filled size for a window that will be no smaller than `window`: the smallest of `picture`'s shape that holds it
    /// (VirtualDisplaySize.aspectSize, #385's). Nil when there is nothing to ask: the window is no larger than the picture
    /// on either side, it has the picture's shape already, or `most` has no room for it.
    static func size(picture: CGSize, holding window: CGSize, most: CGSize) -> CGSize? {
        guard window.width > picture.width + tolerance || window.height > picture.height + tolerance, !fills(window, picture: picture),
              let filled = VirtualDisplaySize.aspectSize(wanted: picture, accepted: window),
              filled.width <= most.width, filled.height <= most.height else { return nil }
        return filled
    }

    /// Whether a window of `size` fills `picture` by being larger than it, in its shape: the largest of that shape inside it
    /// is all of it but `tolerance` points. A filled size is rounded up, so it is up to a point over on a side.
    static func fills(_ size: CGSize, picture: CGSize) -> Bool {
        guard size.width > picture.width + tolerance || size.height > picture.height + tolerance, picture.width > 0, picture.height > 0 else { return false }
        let scale = min(size.width / picture.width, size.height / picture.height)
        return same(CGSize(width: picture.width * scale, height: picture.height * scale), size)
    }

    static func same(_ a: CGSize, _ b: CGSize) -> Bool {
        abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }

    // MARK: Room for it

    /// The least size most apps insist on is within this: Chrome's 500×375, Notes' 709 wide, a terminal's 720×522.
    static let commonLeast = CGSize(width: 800, height: 600)

    /// Points a side the display has over the window as it is found, so that a window at its least size can be asked for
    /// another (`probe`).
    static let slack: CGFloat = 40

    /// `room`, the display's under its menu bar as the picture needs it, with what filling the picture may ask of it, so that
    /// asking seldom means making the display again: the filled size round the common least, or round the window's own size
    /// where that is smaller (an app's least is never more than what it shows), and `slack` over the window. As it is for a
    /// window no larger than the picture: it goes that small already.
    static func roomier(_ room: CGSize, picture: CGSize, window: CGSize) -> CGSize {
        guard window.width > picture.width + tolerance || window.height > picture.height + tolerance else { return room }
        let least = CGSize(width: min(window.width, commonLeast.width), height: min(window.height, commonLeast.height))
        let filled = size(picture: picture, holding: least, most: CGSize(width: VirtualDisplaySize.maxSide, height: VirtualDisplaySize.maxSide)) ?? .zero
        return CGSize(width: max(room.width, filled.width, window.width + slack), height: max(room.height, filled.height, window.height + slack))
    }

    // MARK: An app that does not keep the size

    /// An app may take the filled size and soon size its window itself again. The stream restarts for a window that
    /// changed its size (StreamCoordinator.windowsChanged), and would fill it, lose it and restart every two seconds. So a
    /// window that lost the filled size within `soon` seconds of its placement, `most` times running, is left at the size it
    /// takes for the picture until another picture (a turn, a text size), another window or a pick; and so is one that was
    /// found at another size that soon `mostMoves` times running, whatever the reason (an app that answers late settles
    /// within three). A change later than that (a sidebar shown, a corner dragged) is a person's or the app's own, and the
    /// window is filled again.
    struct Hold: Equatable {
        static let soon: Double = 5
        static let most = 2
        static let mostMoves = 4

        private var window: UInt32?
        private var picture = CGSize.zero
        /// What the last placement left it at, when, and what it was asked for last.
        private var size = CGSize.zero
        private var since: Double = 0
        private var ask: Ask?
        private var lost = 0, moved = 0
        private var gives: Bool { lost < Self.most && moved < Self.mostMoves }
        /// The last `begin` found the window at another size than it was left at.
        private var changed = false
        /// The last `begin` is the one that gave up, for the log's one line.
        private(set) var gaveUp = false

        /// The rule for placing `window`, found at `found`, for `picture`; nil: not to fill it. `room`: the most a display
        /// may have for it.
        mutating func begin(_ window: UInt32, picture: CGSize, found: CGSize, room: CGSize, now: Double) -> StageFill? {
            gaveUp = false
            guard window == self.window, StageFill.same(picture, self.picture) else { return StageFill(picture: picture) }
            let gave = gives
            changed = !StageFill.same(size, found)
            if changed {
                let soon = now - since < Self.soon
                moved = soon ? moved + 1 : 0
                // It took the filled size when it was asked for it, and has another now.
                if ask == .filled || ask == .retry, StageFill.fills(size, picture: picture), !StageFill.fills(found, picture: picture) {
                    lost = soon ? lost + 1 : 0
                }
            }
            gaveUp = gave && !gives
            return gives ? StageFill(picture: picture, after: ask, at: size, found: found, room: room) : nil
        }

        /// The window was placed for `picture`, is at `size`, and was asked for `ask` last (nil: it was not filled).
        mutating func placed(_ window: UInt32, picture: CGSize, size: CGSize, ask: Ask?, now: Double) {
            if window != self.window || !StageFill.same(picture, self.picture) {
                self = Hold()
                since = now
            } else if changed {
                since = now                                           // else a restart that found it where it was: there since then
            }
            self.window = window
            self.picture = picture
            self.size = size
            self.ask = ask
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
