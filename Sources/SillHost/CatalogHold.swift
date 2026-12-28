import Foundation
import StreamProtocol

/// The picture before the icons, for a device away from home (issues #427 and #484; holding them back until the picture
/// is there is lie5860's idea, pull request #485, and Wangnov's, who measured it). A device that connects is sent every
/// app's icon and a thumbnail of every window (0.5 to 3 MB), and its first keyframe used to queue behind them: 27 s of
/// nothing at 0.3 Mbit/s, 9 s at 1. So away from home these two kinds wait here, one hold a device, and go behind its
/// first picture, while its link is idle. Everything else goes at once as before: the window list, the settings, the
/// installed apps' names, the cursor.
///
/// At home (since 2026-12-28; docs/steps/2026-12-28-weak-home.md) the link shows first what it is (`Pace`): a few go at once,
/// twice as many each time they have arrived, and all the rest as soon as the link has shown that it takes them within
/// `openWithin`, a few hundredths of a second later on a good one, where nothing ever waits again. A few that are not there within `tryBack` say a weak link: from
/// then on the rules below, as away, so its first picture waits behind those few and not behind a megabyte. Only the strip's
/// icons go right behind the first picture there, whether the link rests or not: at home a stream is often more than a weak
/// link carries, and one a second would leave the strip without them for a quarter of a minute.
///
/// - What waits: a newer icon of an app, or thumbnail of a window, takes the older one's place, so the hold is never
///   longer than the Mac's apps and windows are many. The icons of apps with a window in the list go first (the device's
///   strip shows them), then thumbnails and the other icons turn about.
/// - The picture first: nothing goes while the device waits for the running stream's first keyframe, or for one after a
///   loss, or while one is on its way to it. A device that has waited `pictureWait` for a picture (nothing streams: it
///   only lists windows) gets them meanwhile.
/// - Then the strip's icons at once, `stripAtOnce` at most: a dozen are 70 KB, half a second of 1 Mbit/s, once. One by one
///   on a link the picture fills they would each wait behind all of it, and the strip took a quarter of a minute.
/// - Then, once the device has reported (a second after it connected), the rest a few at a time, so that a frame waits behind
///   next to nothing: one on its way at first, and one more for each that came back as quickly as the quickest (so twice as
///   many with each round trip), up to `mostAtOnce`. One that took longer waited behind something: half as many, and none at
///   all for as long again as it waited. So a good link takes them all within half a second, and a slow one in the gaps the
///   picture leaves.
/// - What has arrived is TCP's word (`Link.reached`), but only when it took as long as the device's own round trip: an answer
///   much sooner is some relay's on the way (a tunnel program on this Mac), which takes whatever it is given and queues it in
///   front of the slow link. Then the device's next report (`reported`, once a second) judges what it took.
/// - A device that reports a round trip `lateBy` over its lowest, or none at all, has something queued in front of it:
///   nothing goes until it reports one that is not.
/// - A link that never rests: after `mostWait` one goes anyway, and after a second one of the strip's own icons.
///
/// Nothing here is sent, only decided. StreamServer keeps the hold on its queue, looks every `look` seconds while anything
/// waits, and drops what waits when the Mac locks (the unlock sends all of it again). Pure (Foundation and
/// StreamProtocol's ImageBlob), `now` passed in as seconds on one monotonic clock; checked by Tests/checks/catalog-hold.
struct CatalogHold {
    // MARK: The numbers (docs/steps/2026-12-21-fix-door.md has the measurements behind them)

    /// How often StreamServer looks while anything waits.
    static let look: Double = 0.05
    /// How long a device waits for its first picture before these go anyway: it asks for the Desktop on its first window
    /// list, so a picture is usually on its way a round trip and a second after it connected.
    static let pictureWait: Double = 3
    /// The connection holds no more than this of what it was handed: control messages and the sound, no frame that waits
    /// (`StreamServer.remoteIdleBytes`).
    static let idleBytes = 16 * 1024
    /// How many of the strip's icons go at once behind the picture (about 100 KB).
    static let stripAtOnce = 16
    /// The most of the rest on their way at once (about 200 KB of icons).
    static let mostAtOnce = 32
    /// One that was there and back within this of the quickest met next to nothing in front of it.
    static let slack: Double = 0.2
    /// The device's round trip is late when it is over its lowest by this much.
    static let lateBy: Double = 0.25
    /// How many of their times are remembered, and how many reports' round trips: a path that changed (a VPN that went
    /// from direct to relayed) is judged afresh within them.
    static let remembered = 8, reportsRemembered = 20
    /// On a link that never rests, one goes after this long: a twentieth of a 0.3 Mbit/s link, where the passes of
    /// thumbnails alone used to take two fifths. An icon the strip waits for (an app just opened) sooner.
    static let mostWait: Double = 3, mostWaitListed: Double = 1
    /// A report judges what a relay took only this long after the last of it, beside the round trip: it speaks of the second
    /// before.
    static let reportAfter: Double = 0.5
    /// How long a device that never reports (a test client) is waited for.
    static let reportsWithin: Double = 5

    // MARK: At home, what the link shows itself to be

    enum Pace: Equatable {
        /// At home, not known yet: a few go, then twice as many.
        case trying
        /// A good link at home: nothing waits, now or later.
        case open
        /// Away, or a weak link at home: the picture first, the rest in its gaps.
        case paced
    }
    private(set) var pace: Pace
    private let home: Bool
    /// How often StreamServer looks while it tries.
    static let lookTrying: Double = 0.01
    /// The first few: about 25 KB, a fifth of a second of 1 Mbit/s.
    static let tryFirst = 4
    /// Not there after this long, the lists ahead of them with them: a weak link (under about 5 Mbit/s), or one that answers
    /// late, which the rules for a weak one also suit. What went to try it holds the picture back by less than half a second.
    static let tryBack: Double = 0.125
    /// All that still waits would be there within this long, as fast as the last few came: a good one. 0.8 MB of icons at
    /// 20 Mbit/s are, at 8 not.
    static let openWithin: Double = 0.5
    /// Something else kept them from going for this long (a keyframe on its way): the rules for a weak link, which a good one
    /// also does well by.
    static let tryFor: Double = 1
    private var tries = tryFirst
    /// Those that went last to try it: how many bytes, where they end in everything the connection was handed, and when.
    private var trial: (bytes: Int, end: Int, went: Double)?
    private var trialBytes = 0

    /// How many go now while the link is tried; nil once it has shown itself weak.
    private mutating func trying(_ link: Link, now: Double) -> Int? {
        // TCP says nothing of what arrived: all at once, as at home before.
        guard let reached = link.reached else { return open() }
        if let t = trial {
            if reached >= t.end {
                trial = nil
                let rest = messages.values.reduce(0) { $0 + $1.count }
                if Double(rest) * max(now - t.went, Self.lookTrying) <= Double(t.bytes) * Self.openWithin { return open() }
                tries *= 2
            } else if now - t.went >= Self.tryBack {
                pace = .paced
                return nil
            } else {
                return 0
            }
        }
        guard !link.keyframeBusy, link.waiting <= Self.idleBytes else {
            guard now - waitingSince >= Self.tryFor else { return 0 }
            pace = .paced
            return nil
        }
        trialBytes = 0
        return min(tries, count)
    }

    private mutating func open() -> Int {
        pace = .open
        trial = nil
        return count
    }

    // MARK: What waits, and in which order it goes

    /// What one message is about: a newer one of the same takes its place.
    enum Item: Hashable {
        /// An app's icon, by its bundle ID (kind 4).
        case icon(String)
        /// A window's thumbnail, by its window ID (kind 3).
        case thumbnail(UInt32)
    }

    /// What a message of this kind and payload is about; nil for every kind that never waits, and for a payload that does
    /// not read (it goes at once, as before).
    static func item(_ kind: StreamMessageKind, _ payload: Data) -> Item? {
        switch kind {
        case .appIcon: return ImageBlob.decodeIcon(payload).map { .icon($0.bundleID) }
        case .thumbnail: return ImageBlob.decodeThumbnail(payload).map { .thumbnail($0.windowID) }
        default: return nil
        }
    }

    private var messages: [Item: Data] = [:]
    /// The order they came in, each kind for itself; a newer one keeps the older one's place.
    private var icons: [String] = []
    private var thumbnails: [UInt32] = []
    /// The apps with a window in the list the device was last sent.
    private var shownApps: Set<String> = []
    /// The last that went was a thumbnail: an icon's turn, if one waits.
    private var iconsTurn = false

    var isEmpty: Bool { messages.isEmpty }
    var count: Int { messages.count }
    var iconsWait: Bool { !icons.isEmpty }
    /// How many went, the icons for the log's line too.
    private(set) var iconsGone = 0
    private(set) var thumbnailsGone = 0

    /// `message` (the whole message, as it is sent) waits, in the place of an older one about the same.
    mutating func hold(_ item: Item, _ message: Data, now: Double) {
        if messages.isEmpty { waitingSince = now }
        if messages.updateValue(message, forKey: item) != nil { return }
        switch item {
        case .icon(let app): icons.append(app)
        case .thumbnail(let window): thumbnails.append(window)
        }
    }

    /// The window list the device was just sent: its apps' icons go first, and a thumbnail of a window that is gone goes no
    /// more (the device forgets those).
    mutating func listed(_ windows: [(id: UInt32, app: String)]) {
        shownApps = Set(windows.map(\.app))
        let there = Set(windows.map(\.id))
        for gone in thumbnails where !there.contains(gone) { messages[.thumbnail(gone)] = nil }
        thumbnails.removeAll { !there.contains($0) }
    }

    /// The next to go, which no longer waits; nil when nothing does.
    mutating func next() -> Data? {
        if let i = icons.firstIndex(where: shownApps.contains) { return take(icon: i) }
        if !thumbnails.isEmpty, icons.isEmpty || !iconsTurn {
            iconsTurn = true
            thumbnailsGone += 1
            return counted(messages.removeValue(forKey: .thumbnail(thumbnails.removeFirst())))
        }
        return icons.isEmpty ? nil : take(icon: 0)
    }

    private mutating func take(icon i: Int) -> Data? {
        iconsTurn = false
        iconsGone += 1
        return counted(messages.removeValue(forKey: .icon(icons.remove(at: i))))
    }

    private mutating func counted(_ message: Data?) -> Data? {
        trialBytes += message?.count ?? 0
        return message
    }

    /// The Mac locked: nothing that waits may go. Whether an icon was among them (the unlock then sends the device every
    /// icon again).
    mutating func drop() -> Bool {
        defer { messages = [:]; icons = []; thumbnails = [] }
        return !icons.isEmpty
    }

    /// The log's line once no icon waits for the first time: "Catalog → 100.64.0.7:52114: the last of 93 icons went 6.2 s
    /// after it connected." Beside "Catalog → …" at the connection, it says how long a slow link took over them. The
    /// thumbnails are left out: on a slow link some always wait, a new pass coming before the last has gone.
    static func line(_ hold: CatalogHold, endpoint: String, after seconds: Double) -> String {
        let tenths = Int((max(0, seconds) * 10).rounded())
        return "Catalog → \(endpoint): the last of \(hold.iconsGone) icon\(hold.iconsGone == 1 ? "" : "s") went \(tenths / 10).\(tenths % 10) s after it connected."
    }

    // MARK: When the next may go

    /// The device's connection as StreamServer sees it.
    struct Link: Equatable {
        /// No keyframe of the running stream has gone to it yet: it has just connected, or the stream changed.
        var awaitsPicture: Bool
        /// A keyframe is on its way to it, or it waits for one after a loss while frames go, or a clipboard image crosses.
        var keyframeBusy: Bool
        /// The bytes its connection was handed and has not taken.
        var waiting: Int
        /// How far into everything it was handed the other end has acknowledged, by TCP; nil when TCP does not say.
        var reached: Int?
    }

    /// How many of them may be on their way at once.
    private(set) var window = 1.0
    /// The window still doubles with each round trip: nothing has met a queue yet.
    private var growing = true
    /// Those on their way: where each ends in everything the connection was handed, when it went, and whether how long it
    /// took says something of the link: the strip's, gone at once, wait behind each other.
    private var onTheWay: [(end: Int, went: Double, tells: Bool)] = []
    private var atOnce = false
    /// How many more a relay on the way took, which the device's next report judges, and when the last of them went.
    private var unjudged = 0
    private var unjudgedSince = 0.0
    /// The last ones' times to the device and back, and the device's last round trips (both in seconds).
    private var times: [Double] = []
    private var trips: [Double] = []
    /// The device's last report said something waits in front of it.
    private(set) var late = false
    /// Nothing goes before this: one met a queue, which gets as long again to empty.
    private var restUntil = -Double.infinity
    /// The window is halved once a round trip at most.
    private var cutUntil = -Double.infinity
    private let began: Double
    /// Since when it has waited for its picture.
    private var pictureSince: Double
    /// Since when something has waited with nothing going.
    private var waitingSince: Double

    /// A device admitted at `now`; `home`: at home, where the link is tried first.
    init(now: Double, home: Bool = false) {
        began = now; pictureSince = now; waitingSince = now
        self.home = home
        pace = home ? .trying : .paced
    }

    /// The stream changed: the device waits for a first picture again.
    mutating func pictureDue(now: Double) { pictureSince = now }

    /// How many may go now: 0 while they wait. Asked every `look` while anything waits.
    mutating func ready(_ link: Link, now: Double) -> Int {
        note(link.reached, now: now)
        atOnce = false
        guard !isEmpty else { return 0 }
        if pace == .trying, let n = trying(link, now: now) { return n }
        if link.awaitsPicture, now - pictureSince < Self.pictureWait { return 0 }
        let strip = icons.filter(shownApps.contains).count
        let idle = !link.keyframeBusy && link.waiting <= Self.idleBytes
        if idle || home, strip > 0, iconsGone < Self.stripAtOnce {
            atOnce = true
            return min(strip, Self.stripAtOnce - iconsGone)
        }
        if now - waitingSince >= (strip > 0 ? Self.mostWaitListed : Self.mostWait) { return 1 }
        if !idle || late || now < restUntil { return 0 }
        if trips.isEmpty, now - began < Self.reportsWithin { return 0 }
        let room = Int(window) - onTheWay.count - unjudged
        // A window's worth over the round trip rather than all of it at once, which would queue by itself.
        let share = quickest.map { max(1, (window * Self.look / max($0, Self.look)).rounded(.up)) } ?? 1
        return max(0, min(room, Int(share), count))
    }

    /// One went: `end`, everything the connection was handed so far, this one with it.
    mutating func went(end: Int, now: Double) {
        if pace == .trying { trial = (trialBytes, end, now) }
        if pace != .open { onTheWay.append((end, now, !atOnce && pace == .paced)) }
        waitingSince = now
    }

    /// The quickest way to the device and back known: its own reports' and its acknowledgements'.
    private var quickest: Double? { (times + trips).min() }

    /// What TCP says has arrived. One that came back within `slack` of the quickest met next to nothing: the window grows. A
    /// slower one waited behind something: the window halves, and the rest wait as long again as it did, so that they
    /// only ever fill the gaps the picture leaves.
    private mutating func note(_ reached: Int?, now: Double) {
        while let first = onTheWay.first, first.end <= reached ?? .max {
            onTheWay.removeFirst()
            guard first.tells else { continue }
            let took = now - first.went
            // The device's own, or a relay's nearer by: at least half of the device's lowest round trip, once it has told one.
            guard reached != nil, took >= (trips.min() ?? 0) / 2 else {
                unjudged += 1
                unjudgedSince = max(unjudgedSince, first.went)
                continue
            }
            times.append(took)
            if times.count > Self.remembered { times.removeFirst() }
            let over = took - (quickest ?? took)
            if over <= Self.slack {
                window = min(window + (growing ? 1 : 0.5), Double(Self.mostAtOnce))
            } else {
                cut(now: now)
                restUntil = max(restUntil, now + over)
            }
        }
    }

    /// Something met a queue: half the window, once a round trip.
    private mutating func cut(now: Double) {
        guard now >= cutUntil else { return }
        window = max(window / 2, 1)
        growing = false
        cutUntil = now + (quickest ?? 0) + Self.look
    }

    /// The device's report of its last second: its median round trip in milliseconds, negative when no answer came back
    /// (every one waits behind something).
    mutating func reported(rttMs: Int, now: Double) {
        let trip = Double(rttMs) / 1000
        if rttMs >= 0 {
            trips.append(trip)
            if trips.count > Self.reportsRemembered { trips.removeFirst() }
        }
        let lowest = trips.min() ?? 0
        guard rttMs >= 0, trip <= lowest + Self.lateBy else {
            if !late { cut(now: now) }
            late = true
            return
        }
        if late { late = false; unjudged = 0; return }
        // Those a relay took: this report judges them, once it speaks of a time after the last of them.
        guard unjudged > 0, now - unjudgedSince >= Self.reportAfter + lowest else { return }
        unjudged = 0
        window = min(window * 2, Double(Self.mostAtOnce))
    }
}
