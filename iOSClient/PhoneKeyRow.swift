import CoreGraphics

/// The key row of a phone held upright (row 3 of PhonePortraitLayout; KeyRow's `.phone` set in
/// PortraitStreamScreen.swift) and its two switches, Arrow Keys (issue #287, PR #315 by oyyblin) and Function Keys (#297).
///
/// - Both off, the default: the six caps that name a key, esc, tab, ctrl, opt, cmd and shift, equal across the row
///   (`PhonePortraitLayout.caps`), as in the phone layout Noah approved on 2026-09-27.
/// - Arrow Keys on (Settings › Keyboard and Dictation › Keys): the four arrows after shift, ← ↓ ↑ →; Function Keys on: F1 to
///   F12 with a Mac keyboard's icons (FunctionKeys.swift) after those. One row then, which slides sideways as the window
///   thumbnails above it do (`Strip`) and SNAPS (Noah, 2026-12-21: "add it the same way we add the arrow keys, with it being
///   able to snap to the F1-# that fits on the screen"): it never rests with a cap cut in half. As many whole caps as fit
///   at `minCapWidth` or wider fill the row, six at the least, and it rests at `stops` alone: esc at the leading edge; the
///   arrows brought in beside shift; F1 at the leading edge, then the next whole group to F12. One slide goes one stop
///   (`rest`). While it moves the cut caps fade at the edges (`moving`), and a dot for each stop under the row says that
///   there is more, and where (KeyRowDots). VoiceOver's actions on every cap take the row to each other group
///   (`Copy.show`), and to its first cap.
///
/// The halves' key row (an iPad's, the iPhone Duo's inner display upright, the laptop pose's row over the keyboard) has the
/// arrows already; Function Keys adds F1 to F12 there as a second page of the same row, which snaps the same way (`Pages`).
///
/// The switches are the device's own, never sent to the Mac, and the row's room is the same either way, so nothing else on the
/// screen moves. Pure (CoreGraphics only): checked with swiftc, against PhonePortraitLayout's row at every width, in
/// Tests/checks/phone-key-row.
enum PhoneKeyRow {
    /// Arrow Keys, this device's switch (Settings › Keyboard and Dictation › Keys): off unless turned on, read by the
    /// key row and the Settings panel. The device's own preference, never sent.
    static let arrowKeysKey = "Sill.arrowKeys"
    static let arrowKeysDefault = false
    /// Function Keys, this device's switch in the same place: off unless turned on, for the phone's row and the halves'.
    static let functionKeysKey = "Sill.functionKeys"
    static let functionKeysDefault = false

    /// The caps that name a key, esc to shift: the whole row with both switches off.
    static let named = 6
    /// The arrows Arrow Keys adds after them.
    static let arrows = 4
    /// F1 to F12, which Function Keys adds after those.
    static let functions = 12

    /// What a row's caps are, group by group, in their order.
    enum Group: CaseIterable {
        case modifiers, arrows, functions

        var caps: Int {
            switch self {
            case .modifiers: return PhoneKeyRow.named
            case .arrows: return PhoneKeyRow.arrows
            case .functions: return PhoneKeyRow.functions
            }
        }
    }

    /// The groups a phone's row has with these switches.
    static func groups(arrowKeys: Bool, functionKeys: Bool) -> [Group] {
        [.modifiers] + (arrowKeys ? [.arrows] : []) + (functionKeys ? [.functions] : [])
    }

    /// Whether the row slides (`Strip`): with either switch on. Both off, it is the six equal caps, as before.
    static func scrolls(arrowKeys: Bool, functionKeys: Bool) -> Bool { arrowKeys || functionKeys }

    /// Whether Settings offers Arrow Keys: where the stream screen draws a phone's arrangement upright (an
    /// iPhone, the iPhone Duo's cover among them: DuoLayout.phoneArrangement), never on an iPad. Function Keys is offered
    /// everywhere: every device has a key row upright.
    static func offered(phoneArrangement: Bool) -> Bool { phoneArrangement }

    /// A cap of the row that slides is never narrower than this, a touch target's least, but where the six that name a key
    /// would not fit so (Display Zoom's 320 pt: 42 pt each, as with both switches off).
    static let minCapWidth: CGFloat = 44

    /// The row that slides: `groups`' caps, `gap` apart, in a row `rowWidth` wide.
    struct Strip: Equatable {
        let rowWidth: CGFloat
        let gap: CGFloat
        let groups: [Group]
        let count: Int
        /// The caps in view at rest, every one whole: the most that leave each at least `minCapWidth` wide, never fewer than
        /// the six that name a key, all of them where they fit.
        let whole: Int
        /// Every cap's width: `whole` caps and the gaps between them fill the row.
        let capWidth: CGFloat
        /// The caps the row rests with at its leading edge, in order: 0 first, the last with F12 or → at the trailing edge.
        let stops: [Int]

        init(rowWidth: CGFloat, gap: CGFloat, groups: [Group]) {
            self.rowWidth = rowWidth
            self.gap = gap
            self.groups = groups
            count = groups.reduce(0) { $0 + $1.caps }
            // A hundredth of a point's grace: a row where the last cap would be exactly `minCapWidth` keeps it.
            let fits = Int(((rowWidth + gap + 0.01) / (PhoneKeyRow.minCapWidth + gap)).rounded(.down))
            whole = max(1, min(count, max(PhoneKeyRow.named, fits)))
            capWidth = max(0, (rowWidth - CGFloat(whole - 1) * gap) / CGFloat(whole))
            stops = Self.stops(groups, count: count, whole: whole)
        }

        private static func stops(_ groups: [Group], count: Int, whole: Int) -> [Int] {
            let last = max(0, count - whole)
            var stops = [0], start = 0
            for group in groups {
                let end = start + group.caps
                switch group {
                case .modifiers: break
                // Brought in beside what stands before them, the last arrow at the trailing edge.
                case .arrows: stops.append(max(0, end - whole))
                // F1 at the leading edge, then each next whole group; the last stands with F12 at the trailing edge.
                case .functions: stops += stride(from: start, to: end, by: whole).map { min($0, last) }
                }
                start = end
            }
            return stops.reduce(into: []) { if $0.last != $1 { $0.append($1) } }
        }

        /// How far the row has slid when it rests at each of `stops`.
        var rests: [CGFloat] { stops.map { CGFloat($0) * (capWidth + gap) } }
        /// The caps and the gaps between them, end to end.
        var content: CGFloat { CGFloat(count) * capWidth + CGFloat(max(0, count - 1)) * gap }
        /// How far the row slides from its start (0): to its end, the last cap's trailing edge at the row's.
        var maxScroll: CGFloat { max(0, content - rowWidth) }

        /// The first cap of `group`, and the cap at the leading edge where the row rests with that group in view: where
        /// VoiceOver's action takes the row. Nil for a group this row does not have.
        func reach(_ group: Group) -> (cap: Int, stop: Int)? {
            guard let i = groups.firstIndex(of: group) else { return nil }
            let cap = groups[..<i].reduce(0) { $0 + $1.caps }
            return (cap, group == .arrows ? max(0, cap + group.caps - whole) : cap)
        }

        /// The group the row stands at, slid `scrolled` from its start: the one its stop was made for.
        func standing(scrolled: CGFloat) -> Group {
            let stop = stops[PhoneKeyRow.stop(scrolled: scrolled, rests: rests)]
            return groups.last { (reach($0)?.stop ?? .max) <= stop } ?? .modifiers
        }
    }

    /// The halves' row with Function Keys on: its own caps, as they are without, then F1 to F12, each a page as wide as the
    /// row, `gap` apart, so both rest whole.
    struct Pages: Equatable {
        let rowWidth: CGFloat
        let gap: CGFloat
        var rests: [CGFloat] { [0, rowWidth + gap] }
    }

    // MARK: Where it rests

    /// How much of the way to the next stop a slide has to go, with the speed it ends with, to end there.
    static let turn: CGFloat = 1.0 / 3

    /// The stop the row is at, or nearest to, slid `scrolled` from its start.
    static func stop(scrolled: CGFloat, rests: [CGFloat]) -> Int {
        rests.indices.min { abs(rests[$0] - scrolled) < abs(rests[$1] - scrolled) } ?? 0
    }

    /// Where a slide ends: `from`, where the row stood as the finger took it, and `to`, where the finger's speed would carry
    /// it. The next stop that way, past `turn` of the way there, else the one it came from: one group a slide, however hard
    /// the flick, so a slide from the modifiers never ends past F1.
    static func rest(from: CGFloat, to: CGFloat, rests: [CGFloat]) -> CGFloat {
        guard !rests.isEmpty else { return 0 }
        let here = stop(scrolled: from, rests: rests)
        let next = to > rests[here] ? here + 1 : here - 1
        guard rests.indices.contains(next) else { return rests[here] }
        let way = (to - rests[here]) / (rests[next] - rests[here])
        return way >= turn ? rests[next] : rests[here]
    }

    /// How far from a stop the caps cut at the row's edges have faded whole.
    static let fadeWidth: CGFloat = 12

    /// How much the row's edges fade, 0 at a stop, where every cap is whole, to 1 from `fadeWidth` off it on.
    static func moving(scrolled: CGFloat, rests: [CGFloat]) -> CGFloat {
        guard !rests.isEmpty else { return 0 }
        return min(1, abs(rests[stop(scrolled: scrolled, rests: rests)] - scrolled) / fadeWidth)
    }

    /// The words: Settings › Keyboard and Dictation › Keys, and VoiceOver's actions on the row's caps.
    enum Copy {
        /// The group's heading in Settings: the key row's switches.
        static let group = "Keys"
        static let title = "Arrow Keys"
        /// Under the switch.
        static let footnote = "Adds ← ↓ ↑ → after shift in the key row. Swipe the row to reach them."
        /// VoiceOver's action on every cap of the row that slides (#293's), one for each group but the one the row stands at.
        static func show(_ group: Group) -> String {
            switch group {
            case .modifiers: return "Show the modifier keys"
            case .arrows: return "Show the arrow keys"
            case .functions: return "Show the function keys"
            }
        }
    }
}
