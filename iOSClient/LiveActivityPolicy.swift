import Foundation

/// Sill's Live Activities (docs/live-activities-plan.md; Noah, 2026-12-26: "I would like it to be a switch in settings
/// and there to be a checkbox menu or something along those lines that allows users to decide which live activities they
/// want to use instead of having them all, but by default enable them all. Enable live activities by default."): the one
/// switch and the list under it, which kinds this device has, what each lets go on once Sill has left the screen, and
/// every word of theirs in Settings. The device's own, never sent to a Mac.
///
/// A kind is more than a card: it is what lets the thing under it go on. Unticked, or with the switch off, nothing of it
/// runs and the thing ends as it did before there were Live Activities: a transfer after iOS's 30 seconds, the microphone as
/// Sill leaves the screen.
///
/// The files' card is iOS's own. Sill shows one of its own at a time (`Board`), and it never outlives what it says.
///
/// Pure: Foundation and LiveFace (Tests/checks/live-activities). ContinuedTransfer, LiveActivityKeeper and
/// StreamClient+LiveActivities carry it out.
enum LiveActivities {
    /// Each kind, in the order of the list.
    enum Kind: String, CaseIterable, Hashable, Sendable {
        /// Files and photos to and from the Mac, to their end. The card is iOS's own (BGContinuedProcessingTask).
        case files
        /// This device's microphone, while an app on the Mac listens and Share Microphone is on.
        case microphone
        /// The Mac still keeps the session Sill was left with, for iOS's 30 seconds (BackgroundStay): how long, and a tap back.
        case wayBack
    }

    // MARK: The switch and the ticks

    static let key = "Sill.liveActivities"
    static let defaultOn = true
    static func tickKey(_ kind: Kind) -> String {
        switch kind {
        case .files: return "Sill.liveActivity.files"
        case .microphone: return "Sill.liveActivity.microphone"
        case .wayBack: return "Sill.liveActivity.wayBack"
        }
    }

    /// What the person chose: on and every kind ticked unless they said otherwise. The ticks keep while the switch is off.
    struct Choice: Equatable {
        var on = LiveActivities.defaultOn
        var unticked: Set<Kind> = []

        func wants(_ kind: Kind) -> Bool { on && !unticked.contains(kind) }
    }

    /// The choice as UserDefaults holds it (`stored`, its `object(forKey:)`): only what was set by hand is there. A launch
    /// argument's string is read as UserDefaults reads one.
    static func choice(_ stored: (String) -> Any?) -> Choice {
        func flag(_ key: String) -> Bool {
            switch stored(key) {
            case let flag as Bool: return flag
            case let text as String: return NSString(string: text).boolValue
            default: return defaultOn
            }
        }
        return Choice(on: flag(key), unticked: Set(Kind.allCases.filter { !flag(tickKey($0)) }))
    }

    // MARK: Which kinds a device has

    /// `system`: iOS's major version. The iPad app on a Mac has none: nothing there leaves the screen this way.
    static func kinds(system: Int, onMac: Bool) -> [Kind] {
        guard !onMac else { return [] }
        return Kind.allCases.filter { $0 != .files || system >= 26 }
    }

    // MARK: Files on their way

    /// One transfer as its card tells it: which file, how many, how far (Noah, 2026-12-26: "File names can show on the lock
    /// screen. That's totally fine.").
    struct Transfer: Equatable {
        /// Its bytes go out; else they come in.
        var out: Bool
        var files: Int
        /// Its first file's name; nil while none is known, and then the card counts.
        var name: String? = nil
        var moved: UInt64
        var total: UInt64
        /// Before its first byte: the words the chip in Sill has then (the Mac is asked, the files are read).
        var waits: String?
        /// The person began it here, by a tap: Send, Accept, Get Files. iOS lets nothing else go on (Apple: "only in
        /// response to someone’s action"), so files that come unasked keep iOS's 30 seconds.
        var byPerson = true
    }

    /// Whether iOS is asked to let the transfers that run go on: the kind wanted here, one the person began, and Sill not
    /// in the background, where iOS starts none.
    static func asks(wanted: Bool, transfers: [Transfer], inBackground: Bool) -> Bool {
        wanted && !inBackground && transfers.contains { $0.byPerson }
    }

    /// Whether a transfer stops as iOS's 30 seconds in the background are up: not while its card carries it.
    static func stopsAtLimit(carried: Bool) -> Bool { !carried }

    /// Whether the transfer stops with iOS's task for it, which the person's stop on the card and iOS's own end alike: not while
    /// Sill is in front. No card stands over Sill then, so it was iOS, which ends a task that seems to stand still (a transfer that
    /// waits for the Mac's answer, or for photos to come out of the library), and in front the transfer needs none.
    static func stopsWithTask(_ place: Place) -> Bool { place != .front }

    /// What iOS's card says, and its bar. One card for both ways: a second would say the same twice.
    struct Words: Equatable {
        var title: String
        var detail: String
        var moved: Int64
        var total: Int64
    }

    static func words(_ transfers: [Transfer], mac: String) -> Words? {
        guard let first = transfers.first else { return nil }
        let files = transfers.reduce(0) { $0 + $1.files }
        let moved = transfers.reduce(UInt64(0)) { $0 &+ min($1.moved, $1.total) }, total = transfers.reduce(UInt64(0)) { $0 &+ $1.total }
        let what = named(files, first: transfers.lazy.compactMap(\.name).first { !$0.isEmpty }), mac = mac.isEmpty ? String(localized: "your Mac") : mac
        let both = transfers.contains { $0.out != first.out }
        let title = both ? String(localized: "\(what) on their way") : first.out ? String(localized: "Sending \(what) to \(mac)") : String(localized: "Receiving \(what) from \(mac)")
        let waits = moved == 0 ? transfers.compactMap(\.waits).first : nil
        let share = total == 0 ? 0 : Int((Double(moved) / Double(total) * 100).rounded(.down))
        return Words(title: title, detail: waits ?? "\(share)% · \(size(moved, of: total))",
                     moved: Int64(clamping: moved), total: max(1, Int64(clamping: total)))
    }

    /// "Budget.xlsx", "Budget.xlsx and 2 more", or the count alone where no name is known: "3 files".
    private static func named(_ files: Int, first name: String?) -> String {
        guard let name else { return files == 1 ? String(localized: "1 file") : String(localized: "\(files) files") }
        return files == 1 ? short(name) : String(localized: "\(short(name)) and \(files - 1) more")
    }

    /// The most characters of a name on the card: iOS cuts a title at its end, where the Mac's name is.
    static let nameFits = 24

    /// A name that long whole, a longer one cut in its middle: its start and its extension tell it apart.
    static func short(_ name: String) -> String {
        guard name.count > nameFits else { return name }
        let end = (nameFits - 1) / 2
        return "\(name.prefix(nameFits - 1 - end))…\(name.suffix(end))"
    }

    /// "1.2 GB of 2.9 GB": decimal, as Finder and the chip count.
    static func size(_ moved: UInt64, of total: UInt64) -> String { String(localized: "\(size(moved)) of \(size(total))") }

    private static func size(_ bytes: UInt64) -> String {
        for (scale, unit) in [(1e12, "TB"), (1e9, "GB"), (1e6, "MB"), (1e3, "KB")] where Double(bytes) >= scale {
            let v = Double(bytes) / scale
            return v < 9.95 ? String(format: "%.1f", v) + " " + unit : "\(Int(v.rounded())) \(unit)"
        }
        return bytes == 1 ? String(localized: "1 byte") : String(localized: "\(bytes) bytes")
    }

    /// iOS's card is told at most this often, however fast the bytes go: each word to it costs.
    static let tellEvery = 1.0

    /// Whether to tell it `new` now: at once where the title turned, else a change of words a second after the last.
    static func tells(_ new: Words, last: Words?, at: Double, now: Double) -> Bool {
        guard let last, new.title == last.title else { return true }
        return new != last && now - at >= tellEvery
    }

    // MARK: Your microphone

    enum Microphone: Equatable, Sendable {
        case none
        /// It records, and an app on the Mac listens.
        case heard
        /// An app on the Mac listens, and a call on this device has the microphone.
        case paused
    }

    /// `shared`: Share Microphone on for this Mac. `listens`: the Mac says an app uses it. `runs`: it records. `call`: one
    /// holds it, or did as it was last tried.
    static func microphone(shared: Bool, listens: Bool, runs: Bool, call: Bool) -> Microphone {
        guard shared, listens else { return .none }
        return runs ? .heard : call ? .paused : .none
    }

    // MARK: Sill's one card

    /// Where Sill is: in front; leaving or half covered (UIKit's inactive), when iOS still lets a card start; or away.
    enum Place: Equatable, Sendable { case front, leaving, away }

    /// One Sill window's session, as the card needs it.
    struct Window: Equatable, Sendable {
        var id: Int
        var mac: String
        var kind: String?
        var microphone = Microphone.none
        /// It has a session.
        var connected = false
        /// Away from the screen that session has iOS's 30 seconds and no more: Stay Connected in the Background is on, and
        /// no transfer, no microphone and no Picture in Picture keeps it, each of which shows itself.
        var waits = false
        /// Until when, once iOS has said.
        var until: Date?
        /// When the person last used it (systemUptime); nil when never.
        var used: Double?
    }

    /// Everything the card depends on.
    struct Now: Equatable, Sendable {
        var windows: [Window] = []
        var wanted: Set<Kind> = []
        /// iOS lets Sill show Live Activities (its own switch for Sill in Settings).
        var allowed = true
        var place = Place.front
        var device = "iPhone"
        var at = Date(timeIntervalSince1970: 0)
    }

    /// A card as it stands, and the window it is about.
    struct Card: Equatable, Sendable {
        var window: Int
        var face: LiveFace
    }

    enum Step: Equatable, Sendable {
        case none
        /// iOS is asked for a new card; `Board.refused` when it says no.
        case start(Card)
        case change(Card)
        /// Its last word: out of the island at once, off the Lock Screen `lastWordFor` seconds later.
        case finish(Card)
        case end
    }

    /// Sill's one card over time: when it starts, changes and ends. The microphone's starts as the microphone does, in front,
    /// since iOS starts neither for an app that is away; it stands through every pause of a call and ends with the
    /// microphone. Away from the screen the microphone goes on only under its card (`goesOn`): no card, no microphone.
    /// The way back's starts as Sill is left, since iOS starts none a moment later, and goes as the person is back. The
    /// microphone's comes first, and turns into it when the microphone ends with Sill away.
    struct Board: Equatable, Sendable {
        private(set) var card: Card?
        /// Windows whose card went while their microphone went on (iOS ended it, or refused it): none again until Sill has been
        /// away and is back, or the microphone starts anew.
        private var spent: Set<Int> = []
        /// The way back's went (swiped away, or iOS refused it): none again until Sill is back in front.
        private var backSpent = false
        private var place = Place.front

        init() {}

        mutating func look(_ now: Now) -> Step {
            if now.place == .front, place == .away { spent = [] }
            place = now.place
            if place == .front { backSpent = false }
            spent.formIntersection(now.windows.filter { $0.microphone != .none }.map(\.id))
            guard now.allowed else { return ends() }
            return microphone(now) ?? wayBack(now)
        }

        /// The microphone's card; nil when it has none.
        private mutating func microphone(_ now: Now) -> Step? {
            guard now.wanted.contains(.microphone) else { return nil }
            if let card, !card.face.held, let w = now.windows.first(where: { $0.id == card.window }), w.microphone != .none {
                guard now.at < card.face.since.addingTimeInterval(LiveFace.longest) else {
                    spent.insert(card.window)
                    return nil
                }
                return changes(to: Card(window: w.id, face: face(w, since: card.face.since, now)))
            }
            guard let w = now.windows.first(where: { $0.microphone == .heard && !spent.contains($0.id) }), now.place != .away else { return nil }
            let new = Card(window: w.id, face: face(w, since: now.at, now))
            guard card == nil else { return changes(to: new) }
            card = new
            return .start(new)
        }

        /// The way back's card: the session of the window used last, or the one it already shows.
        private mutating func wayBack(_ now: Now) -> Step {
            guard now.wanted.contains(.wayBack), now.place != .front, !backSpent else { return ends() }
            let waiting = now.windows.filter { $0.connected && $0.waits }
            guard let w = waiting.first(where: { $0.id == card?.window })
                    ?? waiting.max(by: { ($0.used ?? -.infinity) < ($1.used ?? -.infinity) }) else {
                // The session it told of is over, with Sill away: its last word. Kept by something else now, it just goes.
                guard let last = card, last.face.what == .held, now.place == .away,
                      now.windows.first(where: { $0.id == last.window })?.connected != true else { return ends() }
                var over = last
                over.face.what = .ended
                over.face.until = nil
                card = nil
                backSpent = true
                return .finish(over)
            }
            let since = card.map { $0.face.held && $0.window == w.id ? $0.face.since : now.at } ?? now.at
            let new = Card(window: w.id, face: LiveFace(what: .held, mac: w.mac, kind: w.kind, device: now.device, since: since, until: w.until))
            if card != nil { return changes(to: new) }
            guard now.place == .leaving else { return .none }
            card = new
            return .start(new)
        }

        private func face(_ w: Window, since: Date, _ now: Now) -> LiveFace {
            LiveFace(what: w.microphone == .paused ? .paused : .hears, mac: w.mac, kind: w.kind, device: now.device, since: since)
        }

        private mutating func changes(to new: Card) -> Step {
            guard new != card else { return .none }
            card = new
            return .change(new)
        }

        private mutating func ends() -> Step {
            guard card != nil else { return .none }
            card = nil
            return .end
        }

        /// iOS would not start it, or ended it by itself.
        mutating func refused() {
            if let card { if card.face.held { backSpent = true } else { spent.insert(card.window) } }
            card = nil
        }

        /// The person swiped it off the Lock Screen: whether that turns Share Microphone off (the mockup's question 3), which
        /// the microphone's does.
        mutating func swiped() -> Bool {
            let stops = card.map { !$0.face.held } ?? false
            refused()
            return stops
        }

        /// This window's microphone goes on although Sill is not in front.
        func goesOn(_ window: Int) -> Bool { card.map { $0.window == window && !$0.face.held } ?? false }
    }

    /// Until when the session waits, from what iOS says it lets Sill run on (`remaining`, UIApplication's
    /// backgroundTimeRemaining, asked for just now); nil while it says nothing of use (a time without end, or none).
    static func until(remaining: Double, now: Date) -> Date? {
        remaining > 1 && remaining <= 180 ? now.addingTimeInterval(remaining) : nil
    }

    /// How long "Your session has ended" stays on the Lock Screen.
    static let lastWordFor: Double = 15 * 60

    /// How long the card counts as true without another word from Sill, and how often Sill says it again: iOS itself turns
    /// it to "Not up to date" when Sill is gone.
    static let trueFor: Double = 120
    static func stale(_ face: LiveFace, now: Date) -> Date { face.until.map { $0.addingTimeInterval(5) } ?? now.addingTimeInterval(trueFor) }
    static let saidEvery: Double = 60

    // MARK: What keeps the session

    /// Sill has left the screen and something with a card keeps it running: the session goes on past iOS's 30 seconds,
    /// without its picture. Files, while iOS carries them; the microphone, while it records under its card.
    /// Paused by a call it does not: iOS lets nothing run for that, so the session has iOS's 30 seconds until the call ends.
    static func keepsSession(filesCarried: Bool, microphone: Microphone, goesOn: Bool) -> Bool {
        filesCarried || hearsMac(microphone: microphone, goesOn: goesOn)
    }

    /// The Mac's sound goes on with the microphone, away from the screen: a call's other half, which until 2026-12-28 stopped as
    /// Sill was left, so the others heard a person who no longer heard them. Exactly as long as the microphone, under the same
    /// card: Stop Microphone, a swipe, a call on this device and the kind without its tick end both. Without the microphone the
    /// sound stops as Sill is left. Mute mutes it as ever.
    static func hearsMac(microphone: Microphone, goesOn: Bool) -> Bool { goesOn && microphone == .heard }

    // MARK: Words in Settings

    enum Copy {
        static let title = String(localized: "Live Activities")

        static func name(_ kind: Kind) -> String {
            switch kind {
            case .files: return String(localized: "Files on Their Way")
            case .microphone: return String(localized: "Your Microphone")
            case .wayBack: return String(localized: "The Way Back")
            }
        }

        /// What stands under a kind's name. `stays`: Stay Connected in the Background is on, without which nothing waits.
        static func line(_ kind: Kind, mac: String, device: String, stays: Bool) -> String {
            switch kind {
            case .files:
                return String(localized: "Files and photos you send or get go on to the end after you leave Sill, and you see how far they are.")
            case .microphone:
                return String(localized: "While an app on \(mac) listens, this \(device)’s microphone and the sound from \(mac) go on after you leave Sill. Your microphone is only heard if you turn on Share Microphone.")
            case .wayBack:
                return stays ? String(localized: "While your session waits, about 30 seconds, you see the time left. One tap brings you back.")
                    : String(localized: "Turn on Stay Connected in the Background to use this.")
            }
        }

        /// Under the card. On: what they are, and what they cost. Off: what happens without them.
        static func footnote(on: Bool, device: String, kinds: [Kind]) -> String {
            guard on else {
                return kinds.contains(.files) ? String(localized: "Turned off, files stop about 30 seconds after you leave Sill, and your microphone stops at once.")
                    : String(localized: "Turned off, your microphone stops as you leave Sill.")
            }
            return device == "iPhone"
                ? String(localized: "See on your Lock Screen, and in the Dynamic Island if your iPhone has one, what goes on after you leave Sill. Each one uses battery only while it goes on.")
                : String(localized: "See on your Lock Screen what goes on after you leave Sill. Each one uses battery only while it goes on.")
        }

        /// iOS's own switch for Sill is off: before the footnote, with a button to it.
        static func blocked(device: String) -> String {
            let system = device == "iPad" ? "iPadOS" : "iOS"
            return String(localized: "Live Activities are off for Sill in \(system)’s Settings, so your microphone stops when you leave Sill.")
        }
        static let openSettings = String(localized: "Open Settings")

        /// What VoiceOver says of a kind's row after its name and sentence.
        static func spoken(ticked: Bool) -> String { ticked ? String(localized: "On") : String(localized: "Off") }
    }
}
