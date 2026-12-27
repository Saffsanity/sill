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
    enum Cap: Hashable { case named(Int), toggle(Toggle), arrow(Int), keyboard, spotlight, function(Int) }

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
        /// The caps in view at rest, every one whole: the most that leave each at least `minCapWidth` wide, never fewer than
        /// the six that name a key, all of them where they fit.
        let whole: Int
        /// Every cap's width: `whole` caps and the gaps between them fill the row.
        let capWidth: CGFloat
        /// The caps the row rests with at its leading edge, in order: 0 first, the last with F12 or → at the trailing edge.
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

        private static func stops(_ groups: [Group], count: Int, whole: Int) -> [Int] {
            let last = max(0, count - whole)
            // From the end: Mic and Camera, the arrows and Spotlight each brought in beside what stands before them, the last one
            // at the trailing edge; no rest of their own where the next such one has all of them still in view.
            var brought: [Int] = [], next: Int? = nil, end = count
            for group in groups.reversed() {
                let start = end - group.caps
                switch group {
                case .modifiers, .tools, .functions: next = nil
                case .toggles, .arrows, .spotlight:
                    if let next, next <= start { break }
                    next = max(0, end - whole)
                    brought.append(max(0, end - whole))
                }
                end = start
            }
            // F1 at the leading edge, then each next whole group; the last stands with F12 at the trailing edge.
            let functions = groups.last == .functions ? stride(from: count - PhoneKeyRow.functions, to: count, by: whole).map { min($0, last) } : []
            return ([0] + brought.reversed() + functions).reduce(into: []) { if $0.last != $1 { $0.append($1) } }
        }

        /// How far the row has slid when it rests at each of `stops`.
        var rests: [CGFloat] { stops.map { CGFloat($0) * (capWidth + gap) } }
        /// The caps and the gaps between them, end to end.
        var content: CGFloat { CGFloat(count) * capWidth + CGFloat(max(0, count - 1)) * gap }
        /// Every cap in view at rest: nothing to slide, so the row is drawn as one that does not. A key in a line that slides goes
        /// down only once the line has let the touch be a press.
        var still: Bool { whole == count }
        /// How far the row slides from its start (0): to its end, the last cap's trailing edge at the row's.
        var maxScroll: CGFloat { max(0, content - rowWidth) }

        /// The first cap of `group`, and the cap at the leading edge where the row rests with that group in view: where
        /// VoiceOver's action takes the row, the first rest with all of it (F1 to F12: with F1 there). Nil for a group this
        /// row does not have.
        func reach(_ group: Group) -> (cap: Int, stop: Int)? {
            guard let i = groups.firstIndex(of: group) else { return nil }
            let cap = groups[..<i].reduce(0) { $0 + $1.caps }
            let stop = group == .functions ? min(cap, max(0, count - whole))
                : stops.first { $0 <= cap && cap + group.caps <= $0 + whole }
            return (cap, stop ?? cap)
        }

        /// The groups VoiceOver's actions offer where the row stands, slid `scrolled` from its start: each one not all in view
        /// there, but F1 to F12 where some of them are at the leading edge.
        func offered(scrolled: CGFloat) -> [Group] {
            let stop = stops[PhoneKeyRow.stop(scrolled: scrolled, rests: rests)]
            return groups.filter { group in
                guard let reach = reach(group) else { return false }
                if group == .functions { return stop < reach.stop }
                return stop > reach.cap || reach.cap + group.caps > stop + whole
            }
        }
    }

    /// The halves' row with a toggle in it: `strip`, which slides, and Keyboard after it, which does not, all as wide. A gap apart
    /// while each is `minCapWidth` wide, else closer, `leastGap` at the least. In view at rest: every cap but F1 to F12 where each
    /// is `narrow` wide or wider so; else those to the last arrow, down to `narrowest`, Spotlight one slide on; else twelve (an iPad window's narrowest).
    /// On the Duo's inner display: esc to shift, Mic, Sound, Camera, Flip, the four arrows and Keyboard, 38.1 pt each, 5 apart (41.1
    /// without Sound). Twelve at 44 pt would leave three of the arrows out of sight.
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
    /// 38.3 pt wide, and a cap of the halves' row down to 38.
    static let wordAir: CGFloat = 3
    static let wordShrink: CGFloat = 0.8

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
        /// The word on a toggle's cap, under its symbol. VoiceOver says the switch's own name (Share Microphone, Share Camera),
        /// and Flip's camera to come (CameraPolicy.Copy.flip).
        static func word(_ toggle: Toggle) -> String {
            switch toggle {
            case .microphone: return "Mic"
            case .sound: return "Sound"     // "Muted" while it is: SoundKey.Copy.word
            case .camera: return "Camera"
            case .flip: return "Flip"
            }
        }
        /// VoiceOver's hint on Flip while it is grey, after iOS's own "dimmed".
        static let flipWaits = "Turn on Share Camera to switch cameras."
        /// VoiceOver's action on every cap of the row that slides (#293's), one for each group not in view (`offered`).
        static func show(_ group: Group) -> String {
            switch group {
            case .modifiers: return "Show the modifier keys"
            case .toggles(let toggles):
                let names = [(Toggle.microphone, "microphone"), (.sound, "sound"), (.camera, "camera")].filter { toggles.contains($0.0) }.map(\.1)
                let list = names.count < 3 ? names.joined(separator: " and ") : "\(names[0]), \(names[1]) and \(names[2])"
                return "Show the \(list) key" + (toggles.count > 1 ? "s" : "")
            case .arrows: return "Show the arrow keys"
            case .tools: return "Show the keyboard key"
            case .spotlight: return "Show the Spotlight key"
            case .functions: return "Show the function keys"
            }
        }
    }
}
