import Foundation

/// A key row of one's own (Noah, 2026-12-27): which keys it has, in which order, how wide each is, which are pinned so that
/// they are on every page, and how all of it falls on a row of any width. The rule and its numbers are those of the mockup he
/// tried on his phone (".45 by 45 feels right under my thumb"), and Tests/checks/key-row-layout runs the mockup's own cases
/// against it.
///
/// - One key, 45 by 45 points, on every device. A key's width is Regular (1), Wide (1½) or Extra Wide (2 of them, the gap
///   between counted in). Two keys are never closer than `least`; a leftover half opens the gaps, to `most` at the most, and
///   keys never stretch.
/// - Keys go in their order until the next one does not fit; that one starts the next line or page, and nothing jumps ahead.
///   The four arrows are one entry, together always.
/// - Pinned keys take less than half the row. Where fewer fit than are pinned (the iPhone Duo closed, an iPad's small window),
///   those next to the line go to the front of page 1 until there is room again; nothing kept is changed by that.
/// - A key this Mac cannot do now (`KeyRowKey.Need`) keeps its place in what is saved and is not drawn; the rest closes up.
///
/// A device has a layout for each screen (`Slot`): an iPhone its own, an iPad its own, the iPhone Duo one for the outer screen
/// and one for the inner one, which it also uses folded like a laptop. None saved is the row as Sill draws it without this file
/// (PhoneKeyRow): that is the preset Sill's Own.
///
/// Pure (Foundation): the keys are in KeyRowKeys.swift, what is saved in KeyRowStore.swift.
struct KeyRowLayout: Codable, Equatable {
    enum Width: Double, Codable, CaseIterable { case regular = 1, wide = 1.5, extraWide = 2 }
    enum Side: String, Codable { case left, right }

    /// What a person set for a key of their own: a combination, something it types, or what the Mac runs or opens.
    struct Own: Codable, Equatable {
        /// The word on the key.
        var name: String
        /// KeyModifiers' bits and the HID usage, of a combination.
        var modifiers: UInt64?
        var usage: UInt16?
        /// What a snippet types.
        var text: String?
        /// What the Mac is given for a key it does itself: a shortcut's identifier, a folder or a web address (MacKeyAsk.with).
        var with: String?
        /// The app Open opens, by its bundle identifier, in place of `with`.
        var app: String?
        /// The shortcut's or the app's whole name, for the editor: the key has room for nine letters.
        var what: String?
    }

    struct Entry: Codable, Equatable {
        /// Its own in this layout, so two keys of a kind are told apart.
        var id: Int
        /// The key (`KeyRowKeys`), or `pageBreak`.
        var key: String
        var width: Width = .regular
        var own: Own?

        static let pageBreak = "brk"
        static let arrows = "A"
        static let keyboard = "kb"
        var isBreak: Bool { key == Self.pageBreak }
        /// How many keys it is: the arrows are four.
        var count: Int { isBreak ? 0 : key == Self.arrows ? 4 : 1 }
        /// How much of a row it takes, in Regular keys.
        var size: Double { Double(count) * width.rawValue }
    }

    /// The keys that are swiped, and the ends of pages a person put among them.
    var list: [Entry] = []
    /// The pinned ones, from the line that parts them to the corner.
    var pins: [Entry] = []
    var side: Side = .right
    /// The preset it began as, and whether it is still just that.
    var preset: String?
    var edited = false

    var all: [Entry] { list + pins }

    // MARK: One key, and how many fit

    static let key: Double = 45
    static let least: Double = 4
    static let most: Double = 24
    /// Between the two lines of an iPad's small window.
    static let lineGap: Double = 5

    /// How many Regular keys fit in a row `width` points wide.
    static func across(_ width: Double) -> Int { max(0, Int(((width + least + 0.01) / (key + least)).rounded(.down))) }
    /// The gap between them on a full page.
    static func gap(_ width: Double) -> Double {
        let n = across(width)
        return n > 1 ? (width - Double(n) * key) / Double(n - 1) : least
    }
    /// The most that can be pinned, of a row that holds `across`: always less than half.
    static func pinLimit(across n: Int) -> Int { max(0, (n + 1) / 2 - 1) }
    /// A key's width in points: 45, 69.5 or 94.
    static func points(_ width: Width) -> Double { width.rawValue * (key + least) - least }
    static func size(_ entries: [Entry]) -> Double { entries.reduce(0) { $0 + $1.size } }

    // MARK: How it falls on a row

    enum Source: Equatable { case list, pins }

    /// An entry where the row draws it: `width` is its own, but the arrows', which are Regular where four wide ones are
    /// too many for a page.
    struct Item: Equatable {
        var entry: Entry
        var source: Source
        /// Its place in `list` or `pins`.
        var index: Int
        var width: Width
        var size: Double { Double(entry.count) * width.rawValue }
        /// Its keys' own points, without the gaps between.
        var points: Double { Double(entry.count) * KeyRowLayout.points(width) }
    }

    struct Page: Equatable {
        var lines: [[Item]]
        /// Where in `list` the page's end before it is, for a page a person began; nil for one that began by itself.
        var brokenBy: Int?
    }

    struct Fit: Equatable {
        let width: Double
        /// Regular keys across, the most that can be pinned, and the gap of a full page.
        let across: Int
        let limit: Int
        let gap: Double
        /// The pinned keys here, from the line to the corner, and those that did not fit and lead page 1.
        let kept: [Item]
        let out: [Item]
        /// What each line of a page holds, in Regular keys.
        let caps: [Double]
        let pages: [Page]
        /// A page a person began at the end with nothing on it yet: the editor shows it, the row does not.
        let emptyEnd: Bool

        var pinned: Double { kept.reduce(0) { $0 + $1.size } }
        /// What the pinned keys take of a line, the gap before them with them.
        var pinnedPoints: Double { kept.reduce(0) { $0 + $1.points + Double($1.entry.count) * gap } }

        /// The room line `line` of a page has: the last one shares it with the pinned keys.
        func room(line: Int) -> Double { line == caps.count - 1 ? width - pinnedPoints : width }

        /// The gap between the keys of a line: what fills its room, up to `most`. The last of several pages keeps its empty
        /// room, and so does a line too empty to spread.
        func spread(page: Int, line: Int) -> Double {
            let items = pages[page].lines[line], keys = items.reduce(0) { $0 + $1.entry.count }
            guard keys > 1, !(pages.count > 1 && page == pages.count - 1) else { return gap }
            let open = (room(line: line) - items.reduce(0) { $0 + $1.points }) / Double(keys - 1)
            return open > KeyRowLayout.most ? gap : open
        }

        /// The page the entry `id` is on; a pinned one is on all of them.
        func page(of id: Int) -> Int? { pages.firstIndex { $0.lines.contains { $0.contains { $0.entry.id == id } } } }
        /// Each page's first entry.
        var firsts: [Entry] { pages.compactMap { $0.lines.first { !$0.isEmpty }?.first?.entry } }
    }

    /// This layout on a row `width` points wide, in `lines` lines, without the keys `hidden` says are not here now.
    func fit(width: Double, lines: Int = 1, hidden: (Entry) -> Bool = { _ in false }) -> Fit {
        let n = Self.across(width), limit = Self.pinLimit(across: n)
        var kept = pins.enumerated().filter { !hidden($0.element) }.map { Item(entry: $0.element, source: .pins, index: $0.offset, width: $0.element.width) }
        var out: [Item] = []
        while kept.reduce(0, { $0 + $1.size }) > Double(limit) { out.append(kept.removeFirst()) }
        let pinned = kept.reduce(0) { $0 + $1.size }
        let caps = lines == 2 ? [Double(n), Double(n) - pinned] : [Double(n) - pinned]
        let swiped = out + list.enumerated().filter { !hidden($0.element) }.map { Item(entry: $0.element, source: .list, index: $0.offset, width: $0.element.width) }
        let (pages, emptyEnd) = Self.flow(swiped, caps: caps)
        return Fit(width: width, across: n, limit: limit, gap: Self.gap(width), kept: kept, out: out, caps: caps, pages: pages, emptyEnd: emptyEnd)
    }

    private static func flow(_ items: [Item], caps: [Double]) -> ([Page], Bool) {
        let blank = [[Item]](repeating: [], count: caps.count), smallest = caps.min() ?? 0
        var pages = [Page(lines: blank)], line = 0, used = 0.0
        func fresh(_ by: Int?) { pages.append(Page(lines: blank, brokenBy: by)); line = 0; used = 0 }
        var empty: Bool { pages[pages.count - 1].lines.allSatisfy(\.isEmpty) }
        for var item in items {
            if item.entry.isBreak {
                if !empty { fresh(item.index) }
                continue
            }
            if item.entry.key == Entry.arrows, item.size > smallest { item.width = .regular }
            // A row narrower than one key (no device has one) still shows it, on a page of its own.
            while used + item.size > caps[line] + 0.001 {
                if line + 1 < caps.count { line += 1; used = 0 }
                else if empty { break }
                else { fresh(nil) }
            }
            pages[pages.count - 1].lines[line].append(item)
            used += item.size
        }
        guard pages.count > 1, empty else { return (pages, false) }
        pages.removeLast()
        return (pages, true)
    }

    // MARK: Where a layout starts

    /// A preset's keys on a row `across` keys wide: `list` and `pins`, without the ones `hidden`, then keys of page 1 made Wide
    /// where the row would not fill up otherwise, cmd and shift first (Noah: "some devices should start with wide keys so the
    /// row still fills up like today").
    static func start(_ preset: String, list: [Entry], pins: [Entry], across n: Int, hidden: (Entry) -> Bool = { _ in false }) -> KeyRowLayout {
        let limit = Double(pinLimit(across: n))
        var pins = pins, out: [Entry] = []
        while size(pins.filter { !hidden($0) }) > limit { out.append(pins.removeFirst()) }
        var made = KeyRowLayout(list: out + list, pins: pins, preset: preset)
        let room = Double(n) - size(pins.filter { !hidden($0) })
        var used = 0.0, one: [Int] = []
        for (i, entry) in made.list.enumerated() where !hidden(entry) {
            if entry.isBreak || used + entry.size > room { break }
            one.append(i)
            used += entry.size
        }
        func rank(_ i: Int) -> Int { widened.firstIndex(of: made.list[i].key) ?? widened.count }
        // In the order of `widened`, then the row's.
        for i in one.enumerated().sorted(by: { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }).map(\.element)
        where made.list[i].width == .regular && used + made.list[i].size / 2 <= room {
            used += made.list[i].size / 2
            made.list[i].width = .wide
        }
        let held = size(made.pins.filter { !hidden($0) })
        if let i = made.pins.firstIndex(where: { $0.key == Entry.keyboard }), !one.isEmpty, one.allSatisfy({ made.list[$0].width != .regular }),
           used + held + 0.5 <= Double(n), held + 0.5 <= limit {
            made.pins[i].width = .wide
        }
        return made.numbered()
    }
    private static let widened = ["cmd", "shift", "opt", "ctrl", "tab", "esc"]

    /// Every entry with an id of its own, those it has kept.
    func numbered() -> KeyRowLayout {
        var made = self, next = (all.map(\.id).max() ?? 0) + 1, seen: Set<Int> = []
        func number(_ entries: inout [Entry]) {
            for i in entries.indices where entries[i].id <= 0 || !seen.insert(entries[i].id).inserted {
                entries[i].id = next
                seen.insert(next)
                next += 1
            }
        }
        number(&made.list)
        number(&made.pins)
        return made
    }

    // MARK: Changes. Each gives a new layout, or nil where Pinned has no room for it.

    private func changed(_ change: (inout KeyRowLayout) -> Void) -> KeyRowLayout {
        var made = self
        change(&made)
        made.edited = true
        return made.numbered()
    }

    private func pinsFit(_ limit: Int, _ hidden: (Entry) -> Bool) -> Bool { Self.size(pins.filter { !hidden($0) }) <= Double(limit) }

    /// `entry` put in at `at`.
    func adding(_ entry: Entry, to: Source, at: Int, limit: Int, hidden: (Entry) -> Bool = { _ in false }) -> KeyRowLayout? {
        guard !(to == .pins && entry.isBreak) else { return nil }
        let made = changed { $0.insert(entry, to, at) }
        return to == .pins && !made.pinsFit(limit, hidden) ? nil : made
    }

    /// The entry at `index` of `from`, moved to stand before what is at `at` of `to` now.
    func moving(_ from: Source, _ index: Int, to: Source, at: Int, limit: Int, hidden: (Entry) -> Bool = { _ in false }) -> KeyRowLayout? {
        guard entries(from).indices.contains(index), !(to == .pins && entries(from)[index].isBreak) else { return nil }
        let made = changed {
            let entry = $0.remove(from, index)
            $0.insert(entry, to, from == to && at > index ? at - 1 : at)
        }
        return to == .pins && from != .pins && !made.pinsFit(limit, hidden) ? nil : made
    }

    func removing(_ from: Source, _ index: Int) -> KeyRowLayout {
        guard entries(from).indices.contains(index) else { return self }
        return changed { _ = $0.remove(from, index) }
    }

    func resizing(_ from: Source, _ index: Int, to width: Width, limit: Int, hidden: (Entry) -> Bool = { _ in false }) -> KeyRowLayout? {
        guard entries(from).indices.contains(index) else { return nil }
        let was = entries(from)[index].width
        let made = changed { if from == .list { $0.list[index].width = width } else { $0.pins[index].width = width } }
        return from == .pins && width.rawValue > was.rawValue && !made.pinsFit(limit, hidden) ? nil : made
    }

    func settingUp(_ id: Int, _ own: Own) -> KeyRowLayout {
        changed {
            for i in $0.list.indices where $0.list[i].id == id { $0.list[i].own = own }
            for i in $0.pins.indices where $0.pins[i].id == id { $0.pins[i].own = own }
        }
    }

    func pinning(on side: Side) -> KeyRowLayout {
        var made = self
        made.side = side
        return made
    }

    func entries(_ source: Source) -> [Entry] { source == .list ? list : pins }

    private mutating func insert(_ entry: Entry, _ to: Source, _ at: Int) {
        if to == .list { list.insert(entry, at: min(max(0, at), list.count)) } else { pins.insert(entry, at: min(max(0, at), pins.count)) }
    }

    private mutating func remove(_ from: Source, _ index: Int) -> Entry { from == .list ? list.remove(at: index) : pins.remove(at: index) }

    /// Where Move Left (`by` -1) or Move Right (+1) takes the entry at `index`, on screen: one place past the next entry that
    /// is there, those `hidden` skipped; nil at an end. The pinned ones on the left run the other way, from the line on
    /// the right of them to the corner.
    func step(_ from: Source, _ index: Int, by: Int, hidden: (Entry) -> Bool = { _ in false }) -> Int? {
        let entries = entries(from), way = from == .pins && side == .left ? -by : by
        var i = index + way
        while entries.indices.contains(i), hidden(entries[i]) { i += way }
        guard entries.indices.contains(i) else { return nil }
        return way > 0 ? i + 1 : i
    }

    /// One of Settings' switches (Arrow Keys, Function Keys, Sound Key) turned while the row is one's own: on, the keys it
    /// adds go to the end where the row lacks them; off, they go.
    func with(_ keys: [String], on: Bool) -> KeyRowLayout {
        let has = Set(all.map(\.key)), lacks = keys.filter { !has.contains($0) }
        if on {
            guard !lacks.isEmpty else { return self }
            return changed { $0.list += lacks.map { Entry(id: 0, key: $0) } }
        }
        guard keys.contains(where: has.contains) else { return self }
        return changed {
            $0.list.removeAll { keys.contains($0.key) }
            $0.pins.removeAll { keys.contains($0.key) }
        }
    }

    /// The same row for the Duo's other screen, `across` keys wide: Keyboard only where the row has it (`keyboard`), and what
    /// is pinned past the limit to the front.
    func carried(across n: Int, keyboard: Bool, hidden: (Entry) -> Bool = { _ in false }) -> KeyRowLayout {
        var made = self
        let own = all.first { $0.key == Entry.keyboard } ?? Entry(id: 0, key: Entry.keyboard)
        made.list.removeAll { $0.key == Entry.keyboard }
        made.pins.removeAll { $0.key == Entry.keyboard }
        if keyboard { made.pins.append(own) }
        var out: [Entry] = []
        while Self.size(made.pins.filter { !hidden($0) }) > Double(Self.pinLimit(across: n)) { out.append(made.pins.removeFirst()) }
        made.list = out + made.list
        made.edited = true
        return made.numbered()
    }

    // MARK: Which screen

    /// The layout a screen uses. An iPhone has the first alone, an iPad the second; the iPhone Duo both, its outer screen the
    /// phone's and its inner one the halves'.
    enum Slot: String, CaseIterable { case phone, halves }

    /// A line as wide as the row's room: the screen less its sides (PhonePortraitLayout.side, PortraitMetrics.padSide).
    static func rowWidth(screen: Double) -> Double { screen - 28 }
    /// The iPhone Duo's two screens upright, for editing the row of the one that is not in use.
    static func duoScreen(_ slot: Slot) -> Double { slot == .phone ? 466 : 669 }
}

/// Where a key let go before the `next` of a zone's keys on screen goes in what is kept (KeyRowEditor's drops): `items` as they stand
/// from the leading edge, `page` nil for Pinned, `lead` with the pinned ones at that edge, which are kept from the line on their
/// other side to the corner.
enum KeyRowAim {
    static func index(next: Int, items: [KeyRowLayout.Item], page: Int?, lead: Bool, list: Int, pins: Int) -> Int {
        guard page != nil else {
            guard !items.isEmpty else { return pins }
            if lead { return next < items.count ? items[next].index + 1 : items[items.count - 1].index }
            return next < items.count ? items[next].index : items[items.count - 1].index + 1
        }
        guard !items.isEmpty else { return list }
        if next < items.count, items[next].source == .list { return items[next].index }
        if next > 0, items[next - 1].source == .list { return items[next - 1].index + 1 }
        return 0
    }
}

/// The editor's hint (Noah, 2026-12-27: "some sort of animation that shows that tapping an icon gives the option to scale it or
/// customize it"): one key lifts, its options show beside it while it grows to Wide and Extra Wide and back, and it settles.
/// Twice at each opening of the editor, until the person has tapped a key once; then never again on this device, Reset Key Row
/// or not. It ends by itself, so nothing moves on a screen left open. With Reduce Motion a line says it instead (KeyRowCopy.hint).
enum KeyRowHint {
    enum Step: Equatable {
        case rest, lifted
        /// Its options beside it, this width among them lit.
        case options(KeyRowLayout.Width)
        var width: KeyRowLayout.Width { if case .options(let width) = self { return width } else { return .regular } }
        var shows: Bool { if case .options = self { return true } else { return false } }
    }
    static let once: [(step: Step, seconds: Double)] = [
        (.rest, 1.0), (.lifted, 0.45), (.options(.regular), 1.0), (.options(.wide), 1.0), (.options(.extraWide), 1.0), (.options(.regular), 0.8), (.lifted, 0.25),
    ]
    static let times = 2
    /// Every step of one opening, the last a rest.
    static let steps: [(step: Step, seconds: Double)] = (0..<times).flatMap { _ in once } + [(.rest, 0)]
    static let tappedKey = "Sill.keyRowTapped"

    enum Way: Equatable { case none, moves, words }
    static func way(tapped: Bool, reduceMotion: Bool) -> Way { tapped ? .none : reduceMotion ? .words : .moves }

    /// The key it is about: on page 1, one the arrows are not, near the middle, so that both sides of it show.
    static func key(_ fit: KeyRowLayout.Fit) -> Int? {
        let items = (fit.pages.first?.lines.flatMap { $0 } ?? []).filter { $0.entry.count == 1 }
        return items.isEmpty ? nil : items[(items.count - 1) / 2].entry.id
    }
}

/// The box drawn for Copy Text (KeyRowCopyText): where the picture lies, the box between two points, kept inside it, and the same box
/// in the picture's own pixels.
enum KeyRowBox {
    static func fitted(_ size: CGSize, in room: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0, room.width > 0, room.height > 0 else { return .zero }
        let scale = min(room.width / size.width, room.height / size.height)
        let width = size.width * scale, height = size.height * scale
        return CGRect(x: (room.width - width) / 2, y: (room.height - height) / 2, width: width, height: height)
    }
    static func between(_ a: CGPoint, _ b: CGPoint, within: CGRect) -> CGRect {
        func held(_ p: CGPoint) -> CGPoint { CGPoint(x: min(max(p.x, within.minX), within.maxX), y: min(max(p.y, within.minY), within.maxY)) }
        let a = held(a), b = held(b)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
    static func pixels(_ box: CGRect, of at: CGRect, picture: CGSize) -> CGRect {
        guard at.width > 0, at.height > 0 else { return .zero }
        let x = picture.width / at.width, y = picture.height / at.height
        return CGRect(x: (box.minX - at.minX) * x, y: (box.minY - at.minY) * y, width: box.width * x, height: box.height * y)
            .integral.intersection(CGRect(origin: .zero, size: picture))
    }
}
