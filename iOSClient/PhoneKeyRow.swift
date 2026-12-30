import CoreGraphics

/// The key row of a phone held upright (row 3 of PhonePortraitLayout; KeyRow's `.phone` set in
/// PortraitStreamScreen.swift) and its two switches, Arrow Keys (issue #287, PR #315 by oyyblin) and Function Keys (#297).
///
/// - Both off, the default: the six caps that name a key, esc, tab, ctrl, opt, cmd and shift, equal across the row
///   (`PhonePortraitLayout.caps`), as in the phone layout Noah approved on 2026-09-27.
/// - Arrow Keys on (Settings › Bar and Keys › Keys): the four arrows after shift, ← ↓ ↑ →; Function Keys on: F1 to
///   F12 with a Mac keyboard's icons (FunctionKeys.swift) after those. One row then, which slides sideways as the window
///   thumbnails above it do (`Strip`) and moves by WHOLE SCREENFULS (Noah, 2026-12-25: "the first section should be the
///   zeroeth element in the list to whatever end is that can fit on the screen and then the next snap should be N +1 to 2N").
///   As many whole caps as fit at `minCapWidth` or wider fill the row, six at the least: that is a page, N caps. The next page
///   begins with the first cap that did not fit, and so on; the last may hold fewer, with empty room after them, so a cap is on
///   one page alone, always in the same place. The four arrows stay together (Noah, 2026-12-25: "I like your picks for keeping
///   the arrows together"): where a page would end among them all four begin the next one, and the caps of the page they left
///   widen to fill the row (`Strip.width`), so on a phone with Arrow Keys alone the first page is the six caps it has with it
///   off. No other group is kept together. The row rests at a page's first cap and nowhere else (`stops`). One slide goes
///   one page (`turned`). While it moves the cut caps fade at the edges (`moving`), and a dot for each page under the row says
///   that there is more, and where (KeyRowDots, `Paging`). VoiceOver's actions on every cap take the row to each other group
///   (`Copy.show`). Until then it rested group by group: the arrows, or Spotlight alone, brought in beside what stood before
///   them, so on the iPhone Duo's inner display a flick went one cap (tab first) to bring in Spotlight.
///
/// Mic and Camera (Noah, 2026-12-23: "a mic toggle to the command row … if Microphone is turned on, same with Sill Camera.
/// Scrollable and snappable the same way the arrow keys and f1-f12 work"; "Put the icons right after shift"): Share Microphone
/// and Share Camera as caps, each there only while this Mac takes it from this device (MicrophonePolicy.offersKey,
/// CameraPolicy.offersKey), right after shift, before the arrows. With either the row slides, or holds them all where they fit
/// (the iPhone Duo's cover: eight caps). Flip (Noah, 2026-12-23: "a camera flip front/back toggle … alongside the camera on/off
/// toggle and mic toggle") right beside Camera, wherever Camera is: Camera: Front | Back of Settings, the other one. While this
/// device's Share Camera is off it is greyed out and takes no tap (`live`; Noah: "Instead of the flip toggle disappearing when
/// camera is deactivated, just grey it out"), so no tap on a cap ever changes which caps the row has.
///
/// Sound (SoundKey; Noah, 2026-12-27) between Mic and Camera, for every Mac with sound, unless Sound Key is off in Settings. It is
/// there for nearly everyone, so with it a phone's caps stand closer than 8 pt, `leastGap` at the least, where one more then fits
/// (`gap`), and the halves' go down to 38 pt to keep the arrows in view (`narrowest`). Without it every row is as it was. A row that
/// holds all of its caps does not slide (`still`).
///
/// The halves' key row (an iPad's, the iPhone Duo's inner display upright, the laptop pose's row over the keyboard) has the
/// arrows already; Function Keys adds F1 to F12 there as a second page of the same row, which snaps the same way (`Pages`),
/// with Keyboard at the end of both (`FunctionLine`). Mic, Camera and Flip are right after shift there too, before the arrows
/// (`halves`; Noah, 2026-12-23: "the location of the arrow keys and the toggles changes on inner vs outer screen right now":
/// one order on every screen). Its twelve caps fill the row, so with them it slides as a phone's does, and Keyboard, which has
/// to stay in reach there, stands still at its trailing end (`Pinned`). Its split row (an iPad window narrower than 600 pt) has them in its first line.
///
/// A row is one ordered list of groups, and where it rests, what VoiceOver offers and which cap is which all follow from that
/// list: a person's own order of the groups needs another list, no other rule (Noah wants one later, with widths).
///
/// The switches are the device's own, never sent to the Mac, and the row's room is the same either way, so nothing else on the
/// screen moves. Pure (CoreGraphics only): checked with swiftc, against PhonePortraitLayout's row at every width, in
/// Tests/checks/phone-key-row.
enum PhoneKeyRow {
    /// Arrow Keys, this device's switch (Settings › Bar and Keys › Keys): off unless turned on, read by the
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
    enum Group: Hashable {
        case modifiers, toggles([Toggle]), arrows
        /// The halves' own last caps: Spotlight while the Desktop streams, then Keyboard, always the row's last (2026-12-24: a
        /// finger that has learned the corner finds it there with Mic and Camera, without them and on F1 to F12's page).
        case tools(spotlight: Bool)
        /// Spotlight by itself, in the halves' row that slides, whose Keyboard stands still (`Pinned`).
        case spotlight
        case functions

        var caps: Int {
            switch self {
            case .modifiers: return PhoneKeyRow.named
            case .toggles(let toggles): return toggles.count
            case .arrows: return PhoneKeyRow.arrows
            case .tools(let spotlight): return spotlight ? 2 : 1
            case .spotlight: return 1
            case .functions: return PhoneKeyRow.functions
            }
        }

        /// Its caps, in their order.
        var list: [Cap] {
            switch self {
            case .modifiers: return (0..<caps).map(Cap.named)
            case .toggles(let toggles): return toggles.map(Cap.toggle)
            case .arrows: return (0..<caps).map(Cap.arrow)
            case .tools(let spotlight): return spotlight ? [.spotlight, .keyboard] : [.keyboard]
            case .spotlight: return [.spotlight]
            case .functions: return (0..<caps).map(Cap.function)
            }
        }
    }

    /// One cap of the row, the same one wherever it stands: as Mic or Camera comes or goes with the Mac's switch, every other cap is still itself.
    enum Cap: Hashable {
        case named(Int), toggle(Toggle), arrow(Int), keyboard, spotlight, function(Int)
        /// A key of a row of one's own, by its number there (KeyRowLayout.Entry.id); none of Sill's own rows has one.
        case own(Int)
    }

    /// This device's switches as caps of the row: Share Microphone, the Mac's sound here (SoundKey), Share Camera, and which
    /// camera it shares.
    enum Toggle: Hashable, CaseIterable { case microphone, sound, camera, flip }

    /// The toggles in the row, in their order: Mic and Camera each while this Mac takes it from this device; Sound while the Mac
    /// has sound and Sound Key is on; Flip beside Camera.
    static func toggles(microphone: Bool, sound: Bool = false, camera: Bool) -> [Toggle] {
        (microphone ? [.microphone] : []) + (sound ? [.sound] : []) + (camera ? [.camera, .flip] : [])
    }

    /// Whether a tap on `toggle` does something now: Flip only while this device shares its camera (`sharing`: Share Camera is on
    /// for this Mac); else its cap is grey, and VoiceOver says why (`Copy.flipWaits`).
    static func live(_ toggle: Toggle, sharing: Bool) -> Bool { toggle != .flip || sharing }

    /// The groups a phone's row has with these switches, the toggles right after shift.
    static func groups(toggles: [Toggle] = [], arrowKeys: Bool, functionKeys: Bool) -> [Group] {
        [.modifiers] + (toggles.isEmpty ? [] : [.toggles(toggles)]) + (arrowKeys ? [.arrows] : []) + (functionKeys ? [.functions] : [])
    }

    /// The halves' own caps, without a toggle in the row: all twelve of them in view (eleven without Spotlight).
    static func own(spotlight: Bool) -> [Group] { [.modifiers, .arrows, .tools(spotlight: spotlight)] }

    /// The groups of the halves' row with toggles in it that slide (`Pinned`): a phone's order with its arrows, then Spotlight,
    /// then F1 to F12.
    static func halves(toggles: [Toggle], spotlight: Bool, functionKeys: Bool) -> [Group] {
        groups(toggles: toggles, arrowKeys: true, functionKeys: false) + (spotlight ? [.spotlight] : []) + (functionKeys ? [.functions] : [])
    }

    /// Every cap that slides, in the one order the rows keep: a phone's, and Spotlight in the halves'.
    static let order: [Cap] = halves(toggles: Toggle.allCases, spotlight: true, functionKeys: true).flatMap(\.list)

    /// Whether the row slides (`Strip`): with either switch on, or a toggle in it. Else it is the six equal caps, as before.
    static func scrolls(toggles: [Toggle] = [], arrowKeys: Bool, functionKeys: Bool) -> Bool { arrowKeys || functionKeys || !toggles.isEmpty }

    /// Whether Settings offers Arrow Keys: where the stream screen draws a phone's arrangement upright (an
    /// iPhone, the iPhone Duo's cover among them: DuoLayout.phoneArrangement), never on an iPad. Function Keys is offered
    /// everywhere: every device has a key row upright.
    static func offered(phoneArrangement: Bool) -> Bool { phoneArrangement }

    /// A cap of the row that slides is never narrower than this, a touch target's least, but where the six that name a key
    /// would not fit so (Display Zoom's 320 pt: 42 pt each, as with both switches off).
    static let minCapWidth: CGFloat = 44

    /// How far apart the caps of a phone's row that slides stand: `gap`, or with Sound in it closer, `leastGap` at the least,
    /// where one more cap is then in view, `minCapWidth` wide. On the iPhone Duo's cover Mic, Sound and Camera are then all in
    /// view (44 pt each, 5.25 apart), and an iPhone 375 pt wide has Sound without a slide.
    static func gap(rowWidth: CGFloat, gap: CGFloat, groups: [Group]) -> CGFloat {
        guard groups.contains(where: { if case .toggles(let toggles) = $0 { return toggles.contains(.sound) } else { return false } }) else { return gap }
        // The most caps at `least` apart, as far apart as they can be at `minCapWidth` each: `gap` where that many fit so anyway.
        let least = min(gap, leastGap), fits = Int(((rowWidth + least + 0.01) / (minCapWidth + least)).rounded(.down))
        let most = min(groups.reduce(0) { $0 + $1.caps }, fits)
        guard most > 1 else { return gap }
        return max(least, min(gap, (rowWidth - CGFloat(most) * minCapWidth) / CGFloat(most - 1)))
    }

    /// The row that slides: `groups`' caps, `gap` apart, in a row `rowWidth` wide.
    struct Strip: Equatable {
        let rowWidth: CGFloat
        let gap: CGFloat
        let groups: [Group]
        let count: Int
        /// The caps of a page, every one whole: the most that leave each at least `minCapWidth` wide, never fewer than the six
        /// that name a key, all of them where they fit. Fewer on the page the arrows left, and on the last.
        let whole: Int
        /// A cap's width, `whole` of them and the gaps between them filling the row: every cap's but those of the page the arrows
        /// left (`width`).
        let capWidth: CGFloat
        /// The caps the row rests with at its leading edge, each page's first: 0, then `whole` on from the one before, or the
        /// first arrow where a page that long would end among the arrows.
        let stops: [Int]

        /// Every cap, in the row's order.
        var caps: [Cap] { groups.flatMap(\.list) }

        /// `least`: the caps in view whatever their width, a phone's six that name a key; `most`: never more than these (the
        /// halves' row, whose Keyboard is as wide as they are: `Pinned`).
        init(rowWidth: CGFloat, gap: CGFloat, groups: [Group], least: Int = PhoneKeyRow.named, most: Int = .max) {
            self.rowWidth = rowWidth
            self.gap = gap
            self.groups = groups
            count = groups.reduce(0) { $0 + $1.caps }
            // A hundredth of a point's grace: a row where the last cap would be exactly `minCapWidth` keeps it.
            let fits = Int(((rowWidth + gap + 0.01) / (PhoneKeyRow.minCapWidth + gap)).rounded(.down))
            whole = max(1, min(count, most, max(least, fits)))
            capWidth = max(0, (rowWidth - CGFloat(whole - 1) * gap) / CGFloat(whole))
            stops = Self.stops(groups, count: count, whole: whole)
        }

        /// Each page's first cap: `whole` caps a page, but none ends among the four arrows. (A page shorter than the arrows, which
        /// no row has, would run on through them.)
        private static func stops(_ groups: [Group], count: Int, whole: Int) -> [Int] {
            let arrow = groups.prefix { $0 != .arrows }.reduce(0) { $0 + $1.caps }     // the first one; `count` in a row without them
            var stops = [0]
            while let first = stops.last, first + whole < count {
                let next = first + whole
                let cut = arrow < next && next < arrow + PhoneKeyRow.arrows
                stops.append(cut && arrow > first ? arrow : next)
            }
            return stops
        }

        /// The width of the cap at `index`: `capWidth`, or on the page the arrows left as much as fills the row with the caps that
        /// stayed. The last page keeps its empty room, and `capWidth`.
        func width(at index: Int) -> CGFloat {
            let page = page(at: index)
            guard stops.indices.contains(page + 1) else { return capWidth }
            let caps = CGFloat(stops[page + 1] - stops[page])
            return max(0, (rowWidth - (caps - 1) * gap) / caps)
        }

        /// How far the row has slid when it rests at each of `stops`: every page fills the row, but the last.
        var rests: [CGFloat] { stops.indices.map { CGFloat($0) * (rowWidth + gap) } }
        /// Every page end to end, the last as wide as the others whatever it holds: its empty room is part of what slides.
        var content: CGFloat { CGFloat(stops.count) * (rowWidth + gap) - gap }
        /// Every cap in view at rest, so there is one page: nothing to slide, and the row is drawn as one that does not. A key in a
        /// line that slides goes down only once the line has let the touch be a press.
        var still: Bool { stops.count == 1 }
        /// How far the row slides from its start (0): to its last page.
        var maxScroll: CGFloat { max(0, content - rowWidth) }
        /// Each page's first cap.
        var firsts: [Cap] { let caps = caps; return stops.map { caps[$0] } }

        /// The page that has the cap at `index`.
        func page(at index: Int) -> Int { stops.lastIndex { $0 <= index } ?? 0 }

        /// The page with `key`, the cap that was first on screen, once the row is another: another width, other groups. With
        /// `key` not in this row, the next cap after it in the one order (`order`) that is, else the last one before it.
        func page(keeping key: Cap) -> Int {
            let caps = caps, all = PhoneKeyRow.order
            guard let old = all.firstIndex(of: key) else { return 0 }
            for one in Array(all[old...]) + all[..<old].reversed() {
                if let index = caps.firstIndex(of: one) { return page(at: index) }
            }
            return 0
        }

        /// Where VoiceOver's action for `group` goes from `page`: the page with its first cap, and that cap; with that one on
        /// `page` already and the group running on, the next page and the first of its caps there. Nil for a group this row
        /// does not have.
        func reach(_ group: Group, from page: Int) -> (cap: Int, page: Int)? {
            guard let i = groups.firstIndex(of: group) else { return nil }
            let cap = groups[..<i].reduce(0) { $0 + $1.caps }, there = self.page(at: cap)
            guard there == page, self.page(at: cap + group.caps - 1) > page else { return (cap, there) }
            return (stops[page + 1], page + 1)
        }

        /// The groups VoiceOver's actions offer on `page`: each one not all in view there, but F1 to F12 where some of them are.
        func offered(page: Int) -> [Group] {
            var first = 0
            return groups.filter { group in
                let from = self.page(at: first), to = self.page(at: first + group.caps - 1)
                first += group.caps
                return group == .functions ? page < from : from != page || to != page
            }
        }
    }

    /// The halves' row with a toggle in it: `strip`, which slides, and Keyboard after it, which does not, all as wide. A gap apart
    /// while each is `minCapWidth` wide, else closer, `leastGap` at the least. In view at rest: every cap but F1 to F12 where each
    /// is `narrow` wide or wider so; else those to the last arrow, down to `narrowest`, Spotlight first on the next page; else twelve (an iPad window's narrowest;
    /// with all three toggles the twelfth is ↑, so the arrows begin the next page there, as on a phone, and the nine before them
    /// widen beside Keyboard, which keeps its width).
    /// On the Duo's inner display: esc to shift, Mic, Sound, Camera, Flip, the four arrows and Keyboard, 38.1 pt each, 5 apart
    /// (41.1 without Sound). Twelve at 44 pt would leave three of the arrows out of sight.
    struct Pinned: Equatable {
        let strip: Strip

        init(rowWidth: CGFloat, gap: CGFloat, groups: [Group]) {
            let count = groups.reduce(0) { $0 + $1.caps }
            let own = count - (groups.last == .functions ? PhoneKeyRow.functions : 0)
            let arrows = own - (groups.contains(.spotlight) ? 1 : 0)
            func holds(_ caps: Int, _ least: CGFloat) -> Bool { rowWidth >= CGFloat(caps + 1) * least + CGFloat(caps) * PhoneKeyRow.leastGap }
            let most = holds(own, PhoneKeyRow.narrow) ? own : holds(arrows, PhoneKeyRow.narrowest) ? arrows : 0
            let whole = min(count, max(PhoneKeyRow.functions, most)), gaps = CGFloat(whole)
            let room = (rowWidth - (gaps + 1) * PhoneKeyRow.minCapWidth) / gaps
            let close = min(gap, max(room, PhoneKeyRow.leastGap))
            let cap = max(0, (rowWidth - gaps * close) / (gaps + 1))
            strip = Strip(rowWidth: max(0, rowWidth - cap - close), gap: close, groups: groups, least: whole, most: whole)
        }

        /// How far right of the sliding line's middle the whole row's is: half of Keyboard's cap and of the gap before it.
        /// The row's dots stand there, under the middle of all that the person sees as one row; under the line's own middle
        /// they stood under a cap (Mic, on the iPhone Duo's inner display) and read as that cap's (Noah, 2026-12-24).
        var dotsShift: CGFloat { (strip.capWidth + strip.gap) / 2 }
    }

    /// The closest two caps stand, and the narrowest a cap of the halves' row gets so that Spotlight is in view too, and so that the
    /// last arrow is (`Pinned`).
    static let leastGap: CGFloat = 5
    static let narrow: CGFloat = 40
    static let narrowest: CGFloat = 38

    /// The halves' row with Function Keys on: its own caps, as they are without, then F1 to F12, each a page as wide as the
    /// row, `gap` apart, so both rest whole.
    struct Pages: Equatable {
        let rowWidth: CGFloat
        let gap: CGFloat
        var rests: [CGFloat] { [0, rowWidth + gap] }
        /// Each page's first cap, and the page a cap is on.
        static let firsts: [Cap] = [.named(0), .function(0)]
        static func page(of cap: Cap) -> Int { if case .function = cap { return 1 } else { return 0 } }
    }

    /// The last line of F1 to F12's page (all twelve, or F7 to F12 in the split row): `count` of them, then Keyboard at its end,
    /// where the row's own page has it and as wide as there (`own`: that line's caps, Keyboard the last of them). The F caps take
    /// the rest, a gap apart while each is `minCapWidth` wide, else closer (`leastGap`), and only then does Keyboard give way, to
    /// no less than they get. On the Duo's inner display: twelve of 44 pt, 5 apart, and Keyboard as it was.
    struct FunctionLine: Equatable {
        let gap: CGFloat
        let cap: CGFloat
        let keyboard: CGFloat

        init(rowWidth: CGFloat, gap: CGFloat, own: Int, count: Int) {
            let keys = CGFloat(max(1, count)), caps = CGFloat(max(1, own))
            let there = max(0, (rowWidth - (caps - 1) * gap) / caps)
            let close = min(gap, max((rowWidth - there - keys * PhoneKeyRow.minCapWidth) / keys, PhoneKeyRow.leastGap))
            let room = rowWidth - keys * close
            keyboard = max(0, min(there, max(room - keys * PhoneKeyRow.minCapWidth, room / (keys + 1))))
            cap = max(0, (room - keyboard) / keys)
            self.gap = close
        }
    }

    /// The least air at each side of a word on a cap (Mic, Sound, Camera, Flip), and how small the word gets to keep it: Camera is
    /// 39.7 pt wide, 32.5 at 0.8 and 30.6 at 0.75 (letters stand wider apart as they get smaller), and a cap of the halves' row down to 38.
    static let wordAir: CGFloat = 3
    static let wordShrink: CGFloat = 0.75

    // MARK: Where it rests

    /// How much of the way to the next page a slide has to go, with the speed it ends with, to end there.
    static let turn: CGFloat = 1.0 / 3
    /// How far the speed a finger lifts with would carry the row for the slide to be a flick, which goes a page whatever way it
    /// has gone: about 250 pt a second. A third of a wide row's page (an iPad's, 335 pt) takes a hard one.
    static let flick: CGFloat = 125

    /// The stop the row is at, or nearest to, slid `scrolled` from its start.
    static func stop(scrolled: CGFloat, rests: [CGFloat]) -> Int {
        rests.indices.min { abs(rests[$0] - scrolled) < abs(rests[$1] - scrolled) } ?? 0
    }

    /// The page a slide ends on: `page`, the one the row was on, or going to, as the finger took it; `scrolled`, where the finger
    /// lets it go; `to`, where the finger's speed would carry it. A flick: the next page that way, or `page` itself where the row
    /// is still short of it and the flick comes back to it. Slower: the next page that way, past `turn` of the way there, else
    /// `page`. One page a slide, however hard the flick.
    static func turned(page: Int, scrolled: CGFloat, to: CGFloat, rests: [CGFloat]) -> Int {
        guard !rests.isEmpty else { return 0 }
        let here = min(max(0, page), rests.count - 1), carry = to - scrolled
        if abs(carry) >= flick {
            guard (scrolled - rests[here]) * carry >= 0 else { return here }
            return min(max(0, here + (carry > 0 ? 1 : -1)), rests.count - 1)
        }
        let next = to > rests[here] ? here + 1 : here - 1
        guard rests.indices.contains(next) else { return here }
        return (to - rests[here]) / (rests[next] - rests[here]) >= turn ? next : here
    }

    /// The page the row is on, and its lit dot: at rest that page's; under a finger the one the row would go to, let go there;
    /// let go, or taken there by VoiceOver or a new width, the one it is going to, from that moment on.
    struct Paging: Equatable {
        private(set) var page = 0
        private(set) var dot = 0
        /// On its way to `page` by itself.
        private(set) var gliding = false
        private(set) var scrolled: CGFloat = 0

        /// The row has slid to `scrolled`, by a finger or by itself.
        mutating func moved(_ scrolled: CGFloat, rests: [CGFloat]) {
            self.scrolled = scrolled
            guard rests.indices.contains(page) else { return }
            if abs(scrolled - rests[page]) < 0.5 { gliding = false; dot = page }
            else if !gliding {
                // Pages away: no finger's slide, but VoiceOver or a hardware keyboard bringing a cap into view.
                let near = PhoneKeyRow.stop(scrolled: scrolled, rests: rests)
                dot = abs(near - page) > 1 ? near : PhoneKeyRow.turned(page: page, scrolled: scrolled, to: scrolled, rests: rests)
            }
        }

        /// The finger that took the row at `from` lets it go, its speed good for `to`. Caught on its way, the row counts from the
        /// page it was going to; at rest from the one it stood at, wherever VoiceOver or a hardware keyboard had taken it.
        mutating func lifted(from: CGFloat, to: CGFloat, rests: [CGFloat]) {
            let here = gliding ? page : PhoneKeyRow.stop(scrolled: from, rests: rests)
            go(PhoneKeyRow.turned(page: here, scrolled: scrolled, to: to, rests: rests), rests: rests)
        }

        /// The row goes to `page` by itself.
        mutating func go(_ page: Int, rests: [CGFloat]) {
            guard rests.indices.contains(page) else { return }
            self.page = page
            dot = page
            gliding = abs(scrolled - rests[page]) >= 0.5
        }
    }

    /// Right to left the row starts at its right end and slides the other way: how far it has slid from its start, for a line
    /// `content` wide whose left edge is `x` left of the row's; and the same back again.
    static func mirrored(_ x: CGFloat, content: CGFloat, rowWidth: CGFloat, rightToLeft: Bool) -> CGFloat {
        rightToLeft ? content - rowWidth - x : x
    }

    /// How far from a stop the caps cut at the row's edges have faded whole.
    static let fadeWidth: CGFloat = 12

    /// How much the row's edges fade, 0 at a stop, where every cap is whole, to 1 from `fadeWidth` off it on.
    static func moving(scrolled: CGFloat, rests: [CGFloat]) -> CGFloat {
        guard !rests.isEmpty else { return 0 }
        return min(1, abs(rests[stop(scrolled: scrolled, rests: rests)] - scrolled) / fadeWidth)
    }

    /// The words: Settings › Bar and Keys › Keys, and VoiceOver's actions on the row's caps.
    enum Copy {
        /// The group's heading in Settings: the key row's switches.
        static let group = String(localized: "Keys")
        static let title = String(localized: "Arrow Keys")
        /// Under the switch. Not where in the row: after shift in Sill's own, at the end of a row of one's own (KeyRowLayout.with).
        static let footnote = String(localized: "Adds ← ↓ ↑ → to the key row. Swipe the row to reach them.")
        /// The word on a toggle's cap, under its symbol. VoiceOver says the switch's own name (Share Microphone, Share Camera),
        /// and Flip's camera to come (CameraPolicy.Copy.flip).
        static func word(_ toggle: Toggle) -> String {
            switch toggle {
            case .microphone: return String(localized: "Mic")
            case .sound: return String(localized: "Sound")     // "Muted" while it is: SoundKey.Copy.word
            case .camera: return String(localized: "Camera")
            case .flip: return String(localized: "Flip", comment: "Switches between the front and the back camera; it doesn’t mirror the picture")
            }
        }
        /// VoiceOver's hint on Flip while it is grey, after iOS's own "dimmed".
        static let flipWaits = String(localized: "Turn on Share Camera to switch cameras.")
        /// VoiceOver's action on every cap of the row that slides (#293's), one for each group not in view (`offered`).
        static func show(_ group: Group) -> String {
            switch group {
            case .modifiers: return String(localized: "Show the modifier keys")
            case .toggles(let toggles):
                // Each a sentence of its own, for the languages.
                switch (toggles.contains(.microphone), toggles.contains(.sound), toggles.contains(.camera)) {
                case (true, false, false): return String(localized: "Show the microphone key")
                case (false, true, false): return String(localized: "Show the sound key")
                case (true, true, false): return String(localized: "Show the microphone and sound keys")
                case (true, false, true): return String(localized: "Show the microphone and camera keys")
                case (false, true, true): return String(localized: "Show the sound and camera keys")
                case (true, true, true): return String(localized: "Show the microphone, sound and camera keys")
                case (false, false, _): return String(localized: "Show the camera keys")
                }
            case .arrows: return String(localized: "Show the arrow keys")
            case .tools: return String(localized: "Show the keyboard key")
            case .spotlight: return String(localized: "Show the Spotlight key")
            case .functions: return String(localized: "Show the function keys")
            }
        }
    }
}
