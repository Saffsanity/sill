// CatalogHold (Sources/SillHost/CatalogHold.swift): the picture before the icons, for a device away from home (issues
// #427 and #484). What waits and in which order it goes, when the next may go, the rounds, whose word is taken for a
// round's arrival, the device's reports; then a model of the path (a slow link, a relay that hides its queue, a good
// link) with a stream over it, the hold against everything at once as it was; and StreamServer.swift's wiring read as
// text (the file SILL_CHECK_SERVER names, for the mutants; the repository's otherwise). Compiled with StreamProtocol as
// one module (../module.py).
import Foundation

var failures = 0, passes = 0
func check(_ what: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(what)") } else { failures += 1; print("FAIL \(what)") } }
typealias H = CatalogHold
typealias L = CatalogHold.Link

func bytes(_ s: String) -> Data { Data(s.utf8) }
func text(_ d: Data?) -> String { d.map { String(decoding: $0, as: UTF8.self) } ?? "nil" }
/// A link with nothing in the way.
let idle = L(awaitsPicture: false, keyframeBusy: false, waiting: 0, reached: 0)
func link(picture: Bool = false, busy: Bool = false, waiting: Int = 0, reached: Int? = 0) -> L {
    L(awaitsPicture: picture, keyframeBusy: busy, waiting: waiting, reached: reached)
}

// MARK: What waits

check("item: an icon by its app, a thumbnail by its window",
      H.item(.appIcon, ImageBlob.encodeIcon(bundleID: "com.apple.Safari", png: bytes("png"))) == .icon("com.apple.Safari")
      && H.item(.thumbnail, ImageBlob.encodeThumbnail(windowID: 4711, jpeg: bytes("jpeg"))) == .thumbnail(4711))
check("item: every other kind goes at once (the list, the settings, the apps, the cursor, a frame, a menu)",
      [StreamMessageKind.windowList, .hostSettings, .macInfo, .appList, .cursorShape, .cursorKind, .frame, .parameterSets, .pong, .goodbye]
        .allSatisfy { H.item($0, ImageBlob.encodeIcon(bundleID: "a", png: bytes("b"))) == nil })
check("item: a payload that does not read goes at once", H.item(.appIcon, Data()) == nil && H.item(.thumbnail, Data([0, 0, 1])) == nil)

var h = H(relayed: false, now: 0)
check("empty: nothing waits, nothing is next", h.isEmpty && h.count == 0 && h.next() == nil)
h.hold(.icon("a"), bytes("a1"), now: 0); h.hold(.icon("b"), bytes("b1"), now: 0); h.hold(.icon("a"), bytes("a2"), now: 0)
check("a newer one takes the older one's place: two wait, the newer icon first, once", h.count == 2 && text(h.next()) == "a2" && text(h.next()) == "b1" && h.next() == nil && h.isEmpty)

func filled(icons: Int, windows: Int, now: Double = 0, relayed: Bool = false) -> H {
    var h = H(relayed: relayed, now: now)
    h.listed((0..<windows).map { (id: UInt32($0), app: "app\($0)") })
    // The windows' apps last, as a dictionary may give them.
    for i in (0..<icons).reversed() { h.hold(.icon("app\(i)"), bytes("i\(i)"), now: now) }
    for w in 0..<windows { h.hold(.thumbnail(UInt32(w)), bytes("t\(w)"), now: now) }
    return h
}
h = filled(icons: 6, windows: 2)
var order: [String] = []
while let d = h.next() { order.append(text(d)) }
check("the order: the listed windows' apps first, then thumbnails and the other icons turn about: \(order.joined(separator: " "))",
      order == ["i1", "i0", "t0", "i5", "t1", "i4", "i3", "i2"])
check("the count of what went: 6 icons, 2 thumbnails", h.iconsGone == 6 && h.thumbnailsGone == 2)
h = filled(icons: 0, windows: 3)
check("thumbnails alone go in their order", (0..<3).map { _ in text(h.next()) } == ["t0", "t1", "t2"])
h = filled(icons: 3, windows: 3)
h.listed([(id: 1, app: "app2")])
order = []
while let d = h.next() { order.append(text(d)) }
check("a new list: its apps' icons first, and no thumbnail of a window that is gone: \(order.joined(separator: " "))", order == ["i2", "t1", "i1", "i0"])
h = filled(icons: 2, windows: 1)
check("drop (the Mac locked): nothing waits any more, and an icon was among them", h.drop() && h.isEmpty && h.next() == nil && h.count == 0)
h = filled(icons: 0, windows: 2)
check("drop: thumbnails alone say no icon was", !h.drop() && h.isEmpty)
h.hold(.icon("later"), bytes("later"), now: 9)
check("after a drop the unlock's icons wait as any", h.count == 1 && text(h.next()) == "later")

// Everything held comes out once, the newest of each, whatever the mix (2,000 of them).
var seed: UInt64 = 20_261_221
func rnd(_ n: Int) -> Int { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int((seed >> 33) % UInt64(n)) }
var mix = H(relayed: false, now: 0), newest: [String: String] = [:], outOnce = true
for step in 0..<2000 {
    let icon = rnd(2) == 0, k = rnd(40), body = "\(icon ? "i" : "t")\(k)#\(step)"
    mix.hold(icon ? .icon("\(k)") : .thumbnail(UInt32(k)), bytes(body), now: Double(step))
    newest[body.components(separatedBy: "#")[0]] = body
    if rnd(3) == 0 {
        let out = text(mix.next()), key = out.components(separatedBy: "#")[0]
        if newest[key] != out { outOnce = false }
        newest[key] = nil
    }
    if mix.count != newest.count { outOnce = false }
}
while let d = mix.next() { let out = text(d), key = out.components(separatedBy: "#")[0]; if newest[key] != out { outOnce = false }; newest[key] = nil }
check("a random mix: each comes out once, the newest of it, and none is left", outOnce && newest.isEmpty)

// MARK: The picture first

h = filled(icons: 10, windows: 2)
check("before the picture nothing goes", h.ready(link(picture: true), now: 0) == 0 && h.ready(link(picture: true), now: 2.9) == 0)
check("the picture's keyframe on its way: nothing either", h.ready(link(busy: true), now: 0.5) == 0)
check("the picture is there: the first round, one message", h.ready(idle, now: 0.6) == 1)
h = filled(icons: 10, windows: 2)
check("no picture after \(Int(H.pictureWait)) s (nothing streams): they go meanwhile", h.ready(link(picture: true), now: H.pictureWait) == 1)
h = filled(icons: 10, windows: 2)
h.pictureDue(now: 100)
check("the stream changed: the picture first again, for as long", h.ready(link(picture: true), now: 102.9) == 0 && h.ready(link(picture: true), now: 103) == 1)
h = filled(icons: 10, windows: 2, now: 50)
check("a device's wait counts from its own connection", h.ready(link(picture: true), now: 52.9) == 0 && h.ready(link(picture: true), now: 53) == 1)
h = H(relayed: false, now: 0)
check("nothing waits: nothing to go", h.ready(idle, now: 100) == 0)
h = filled(icons: 10, windows: 0)
check("something of the connection's own waits (over \(H.idleBytes) bytes): nothing goes; at that, it does",
      h.ready(link(waiting: H.idleBytes + 1), now: 1) == 0 && h.ready(link(waiting: H.idleBytes), now: 1) == 1)
check("the limit is the server's own idle mark, 16 KB", H.idleBytes == 16 * 1024)

// MARK: The rounds

/// Lets one round go at `at` and has TCP say it is there `took` seconds later; the next round's size.
@discardableResult
func round(_ h: inout H, at: Double, took: Double, position: inout Int) -> Int {
    let n = h.ready(link(reached: position), now: at)
    guard n > 0 else { return 0 }
    for _ in 0..<n { _ = h.next() }
    position += n * 6000
    h.went(end: position, now: at)
    precondition(h.ready(link(reached: position - 1), now: at + took / 2) == 0)
    _ = h.ready(link(reached: position), now: at + took)
    return n
}
h = filled(icons: 400, windows: 0)
var position = 0, sizes: [Int] = []
for k in 0..<8 { sizes.append(round(&h, at: Double(k), took: 0.05, position: &position)) }
check("rounds that arrive as quickly as the quickest double, up to \(H.mostAtOnce): \(sizes)", sizes == [1, 2, 4, 8, 16, 32, 32, 32])
sizes = []
for k in 8..<14 { sizes.append(round(&h, at: Double(k), took: 0.4, position: &position)) }
check("rounds that wait behind something halve, down to one: \(sizes)", sizes == [32, 16, 8, 4, 2, 1])
h = filled(icons: 400, windows: 0); position = 0
_ = round(&h, at: 0, took: 0.05, position: &position)
check("a round within 0.1 s of the quickest is quick, past it is not",
      { var c = h, p = position; round(&c, at: 1, took: 0.149, position: &p); return c.size == 4 }()
      && { var c = h, p = position; round(&c, at: 1, took: 0.16, position: &p); return c.size == 1 }())
h = filled(icons: 400, windows: 0); position = 0
let first = h.ready(link(reached: 0), now: 0)
for _ in 0..<first { _ = h.next() }
h.went(end: 6000, now: 0)
check("nothing more while a round is on its way, however long", (1...14).allSatisfy { h.ready(link(reached: 5999), now: Double($0)) == 0 })
check("…and the next once it is there", h.ready(link(reached: 6000), now: 14.5) > 0)
h = filled(icons: 3, windows: 0); position = 0
_ = round(&h, at: 0, took: 0.05, position: &position)
check("a round is never more than what waits", h.ready(link(reached: position), now: 1) == 2)

// A path whose quickest rounds were quicker than it is now (a VPN gone from direct to relayed) is judged afresh within
// \(H.remembered) rounds.
h = filled(icons: 400, windows: 0); position = 0
for k in 0..<3 { round(&h, at: Double(k), took: 0.05, position: &position) }
for k in 3..<(3 + H.remembered) { round(&h, at: Double(k), took: 0.4, position: &position) }
check("a path that became slower: small rounds at first (\(h.size)), then judged by its own quickest", { var c = h, p = position
    let before = c.size; for k in 20..<24 { round(&c, at: Double(k), took: 0.4, position: &p) }; return before <= 2 && c.size >= 16 }())

// MARK: Whose word

/// One round at `at`, acknowledged at `at + took` and looked at from then on: whether the next may go right then.
func believed(relayed: Bool = false, trips: [Int], took: Double, at: Double = 2) -> Bool {
    var h = filled(icons: 50, windows: 0, relayed: relayed)
    for (k, t) in trips.enumerated() { h.reported(rttMs: t, now: Double(k)) }
    let n = h.ready(link(reached: 0), now: at)
    guard n == 1 else { return false }
    _ = h.next(); h.went(end: 6000, now: at)
    return h.ready(link(reached: 6000), now: at + took) > 0
}
check("TCP's word after the device's own round trip is taken (380 ms: after 0.4 s)", believed(trips: [380, 390], took: 0.4))
check("…and after half of it, but no sooner: a relay's nearer by, which queues in front of the slow link",
      believed(trips: [380, 390], took: 0.19) && !believed(trips: [380, 390], took: 0.18) && !believed(trips: [380, 390], took: 0.05))
check("a short round trip: the next look's word is the device's (40 ms: 0.05 s)", believed(trips: [40], took: 0.05))
check("before the device's first report TCP is believed, but not behind a relay on this Mac",
      believed(trips: [], took: 0.05) && !believed(relayed: true, trips: [], took: 0.05))
check("behind a relay on this Mac, one that never reports is believed after \(Int(H.reportsWithin)) s", believed(relayed: true, trips: [], took: 0.05, at: H.reportsWithin)
      && !believed(relayed: true, trips: [], took: 0.05, at: H.reportsWithin - 0.1))
h = filled(icons: 50, windows: 0)
h.reported(rttMs: 380, now: 0)
_ = h.ready(link(reached: 0), now: 1); _ = h.next(); h.went(end: 6000, now: 1)
_ = h.ready(link(reached: 6000), now: 1.05)
check("a relay's word stays a relay's, however late it is looked at again", (1...8).allSatisfy { h.ready(link(reached: 6000), now: 1.05 + Double($0)) == 0 })

// MARK: The reports

/// A hold whose first round a relay acknowledged at once, on a path of 380 ms: only the reports let the next go.
func relayRound(at: Double = 1) -> H {
    var h = filled(icons: 200, windows: 0)
    h.reported(rttMs: 380, now: 0)
    _ = h.ready(link(reached: 0), now: at); _ = h.next(); h.went(end: 6000, now: at)
    _ = h.ready(link(reached: 6000), now: at + 0.05)
    return h
}
h = relayRound()
h.reported(rttMs: 390, now: 1.5)
check("a report that came too soon to speak of the round judges nothing", h.ready(link(reached: 6000), now: 1.6) == 0)
h.reported(rttMs: 390, now: 2.5)
check("the next one does: fine, and the round doubles", h.ready(link(reached: 6000), now: 2.6) == 2)
h = relayRound()
h.reported(rttMs: 380 + H.lateBy, now: 2.5)
check("a round trip \(H.lateBy) ms over the lowest is still fine", h.ready(link(reached: 6000), now: 2.6) == 2)
h = relayRound()
h.reported(rttMs: 380 + H.lateBy + 1, now: 2.5)
check("over that, something waits in front of the device: nothing goes", h.late && h.ready(link(reached: 6000), now: 2.6) == 0 && h.ready(link(reached: 6000), now: 9) == 0)
h.reported(rttMs: 400, now: 9.5)
check("…until it reports a round trip that is not late: the next round, no larger", !h.late && h.ready(link(reached: 6000), now: 9.6) == 1)
h = relayRound()
h.reported(rttMs: -1, now: 2.5)
check("a second without an answer: every one waits behind something: nothing goes", h.late && h.ready(link(reached: 6000), now: 2.6) == 0)
var big = filled(icons: 400, windows: 0); position = 0
for k in 0..<4 { round(&big, at: Double(k), took: 0.05, position: &position) }
check("a late report halves the round once, however long it stays late", { var c = big; let was = c.size
    c.reported(rttMs: 40, now: 4); c.reported(rttMs: 900, now: 5); let once = c.size; c.reported(rttMs: 900, now: 6); c.reported(rttMs: -1, now: 7)
    return was == 16 && once == 8 && c.size == 8 }())
check("late: TCP's word alone lets nothing go", { var c = big; c.reported(rttMs: 40, now: 4); c.reported(rttMs: 900, now: 5)
    return c.ready(link(reached: position), now: 5.1) == 0 }())
h = filled(icons: 50, windows: 0)
for k in 0..<H.reportsRemembered { h.reported(rttMs: k == 0 ? 20 : 400, now: Double(k)) }
check("a path that became slower is late at first", h.late)
h.reported(rttMs: 400, now: 21)
check("…and judged by its own lowest once the old one is forgotten (\(H.reportsRemembered) reports)", !h.late)
h = filled(icons: 50, windows: 0)
h.reported(rttMs: 380, now: 0)
_ = h.ready(link(reached: nil), now: 1); _ = h.next(); h.went(end: 6000, now: 1)
check("TCP that says nothing: the reports judge", h.ready(link(reached: nil), now: 1.5) == 0 && { h.reported(rttMs: 380, now: 2.5); return h.ready(link(reached: nil), now: 2.6) == 2 }())
h = filled(icons: 50, windows: 0)
h.reported(rttMs: 380, now: 0)
_ = h.ready(link(reached: 0), now: 1); _ = h.next(); h.went(end: 6000, now: 1)
h.reported(rttMs: 380, now: 2.5)
check("a fine report is no word for a round TCP says is still on its way", h.ready(link(reached: 100), now: 2.6) == 0)

// MARK: A link that never rests

h = filled(icons: 50, windows: 0)
check("a link that never rests: one goes after \(Int(H.mostWait)) s, whatever waits in front",
      h.ready(link(busy: true, waiting: 1 << 20), now: H.mostWait - 0.1) == 0 && h.ready(link(busy: true, waiting: 1 << 20), now: H.mostWait) == 1)
_ = h.next(); h.went(end: 6000, now: H.mostWait)
check("…then none for as long again", h.ready(link(busy: true, waiting: 1 << 20, reached: 6000), now: H.mostWait + 14.9) == 0
      && h.ready(link(busy: true, waiting: 1 << 20, reached: 6000), now: H.mostWait * 2) == 1)
h = H(relayed: false, now: 0)
h.hold(.icon("a"), bytes("a"), now: 100)
check("…counted from when something began to wait, not from the connection", h.ready(link(busy: true), now: 101) == 0 && h.ready(link(busy: true), now: 115) == 1)
h = filled(icons: 50, windows: 0)
h.pictureDue(now: 14)
check("…and never before the stream's first picture", h.ready(link(picture: true), now: 15) == 0)

// MARK: The log's line

h = filled(icons: 3, windows: 2)
while h.next() != nil {}
check("the line: \(H.line(h, endpoint: "100.64.0.7:52114", after: 6.24))",
      H.line(h, endpoint: "100.64.0.7:52114", after: 6.24) == "Catalog → 100.64.0.7:52114: the last of 3 icons and 2 thumbnails went 6.2 s after it connected.")
h = filled(icons: 1, windows: 0)
_ = h.next()
check("the line: one icon alone", H.line(h, endpoint: "x", after: 12) == "Catalog → x: the last of 1 icon went 12.0 s after it connected.")

// MARK: The path, modelled
//
// One device behind a first-in, first-out link of `rate` bytes a second and `rtt` seconds; the host's sends queue in
// front of it. TCP acknowledges a byte once the device has it and the word came back; a relay on the way takes the first
// `hidden` bytes at once instead. The device pings every 0.25 s and reports its second's median round trip, as Sill's
// does. A stream of one keyframe, then a frame every 1/fps, a keyframe every 4 s, from `pick` seconds after the device
// connected. Icons of 6 KB and thumbnails of 8 KB (again every 6 s), as the pacing harness sends them. `before`: all of
// them at once at the connection, ahead of the picture, as it was.

struct Path { var rate: Double; var rtt: Double; var hidden = 0 }
struct Video { var key: Int; var delta: Int; var fps: Double; var pick = 0.3 }
struct Outcome {
    var picture = Double.infinity            // the first keyframe whole at the device
    var windowIcons = Double.infinity, icons = Double.infinity   // every listed window's app's icon; every icon
    var iconsCame = 0
    /// Each frame's delay beyond the path's own, in seconds, while icons were still owed; and after.
    var meanwhile: [Double] = [], after: [Double] = []
}
func median(_ v: [Double]) -> Double { v.isEmpty ? 0 : v.sorted()[v.count / 2] }

func run(_ path: Path, _ video: Video?, icons: Int = 119, windows: Int = 11, seconds: Double = 60, before: Bool = false) -> Outcome {
    var out = Outcome()
    var h = H(relayed: false, now: 0)
    h.listed((0..<windows).map { (id: UInt32($0), app: "app\($0)") })
    // The link: bytes put in so far, bytes served so far, and what crosses, in order.
    struct Item { var end: Double; var what: String; var at: Double }
    var put = 0.0, served = 0.0, items: [Item] = [], head = 0
    /// Bytes served, at each step, to look the acknowledgements up half a round trip back.
    var history: [Double] = []
    let dt = 0.005, half = path.rtt / 2
    var trips: [Double] = [], pings: [(host: Double, sent: Double)] = []
    var reports: [(at: Double, ms: Int)] = []
    var nextPing = 0.0, nextSecond = 1.0, nextLook = 0.0, nextFrame = Double.infinity, keyAt = -10.0, nextThumbs = 0.0
    var firstKeyEnd: Double?, streaming = false, nextIcons = false
    var shown = Set((0..<windows).map { "app\($0)" })
    func send(_ bytes: Int, _ what: String, _ t: Double) { put += Double(bytes + 22); items.append(Item(end: put, what: what, at: t)) }
    var t = 0.0
    while t < seconds {
        // What the coordinator hands over.
        if !nextIcons {
            nextIcons = true
            for i in (0..<icons).reversed() { if before { send(6000, "icon app\(i)", t) } else { h.hold(.icon("app\(i)"), bytes("app\(i)"), now: t) } }
        }
        if t >= nextThumbs {
            nextThumbs += 6
            for w in 0..<windows { if before { send(8000, "thumb \(w)", t) } else { h.hold(.thumbnail(UInt32(w)), bytes("t\(w)"), now: t) } }
        }
        if let v = video, !streaming, t >= v.pick { streaming = true; nextFrame = t; h.pictureDue(now: t) }
        if let v = video, t >= nextFrame {
            nextFrame += 1 / v.fps
            let key = t - keyAt >= 4
            if key { keyAt = t }
            send(key ? v.key : v.delta, key ? "key" : "delta", t)
            if firstKeyEnd == nil { firstKeyEnd = put }
        }
        // The link.
        served = min(put, served + path.rate * dt)
        history.append(served)
        while head < items.count, items[head].end <= served + 1e-6 {
            let i = items[head]; head += 1
            let there = t + half
            if i.what == "key", out.picture == .infinity { out.picture = there }
            if i.what == "key" || i.what == "delta" {
                let late = there - i.at - half
                if out.iconsCame < icons { out.meanwhile.append(late) } else { out.after.append(late) }
            } else if i.what.hasPrefix("icon ") {
                out.iconsCame += 1
                shown.remove(String(i.what.dropFirst(5)))
                if shown.isEmpty, out.windowIcons == .infinity { out.windowIcons = there }
                if out.iconsCame == icons { out.icons = there }
            } else if i.what == "pong" {
                trips.append(there - i.at)
            }
        }
        // The device: a ping every 0.25 s (its answer queues at the host half a round trip later), a report a second.
        if t >= nextPing { nextPing += 0.25; pings.append((t + half, t)) }
        while let p = pings.first, p.host <= t { pings.removeFirst(); send(22, "pong", p.sent) }
        if t >= nextSecond {
            nextSecond += 1
            reports.append((t + half, trips.isEmpty ? -1 : Int(median(trips) * 1000)))
            trips = []
        }
        while let r = reports.first, r.at <= t { reports.removeFirst(); h.reported(rttMs: r.ms, now: t) }
        // The host's look.
        if t >= nextLook, !before {
            nextLook += H.look
            // What the other end has: a round trip back at the device, or at once in the relay's buffer.
            let back = max(0, history.count - 1 - Int(path.rtt / dt))
            let reached = path.hidden > 0 ? min(put, served + Double(path.hidden)) : history[back]
            // The connection has taken all but what is beyond 256 KB of the kernel's buffer.
            let waiting = max(0, put - reached - 262_144)
            // The first keyframe "taken": in the kernel's buffer.
            let taken = firstKeyEnd.map { $0 <= reached + 262_144 } ?? false
            let l = L(awaitsPicture: firstKeyEnd == nil, keyframeBusy: firstKeyEnd != nil && !taken, waiting: Int(waiting), reached: Int(reached))
            let n = h.ready(l, now: t)
            if n > 0 {
                for _ in 0..<n { if let d = h.next() { let what = text(d); send(what.hasPrefix("t") ? 8000 : 6000, what.hasPrefix("t") ? "thumb" : "icon \(what)", t) } }
                h.went(end: Int(put), now: t)
            }
        }
        t += dt
    }
    return out
}
func mbit(_ m: Double) -> Double { m * 1e6 / 8 }
func f(_ x: Double) -> String { x == .infinity ? "never" : String(format: "%.2f", x) }

// A stream that fits, with room to spare for the icons: what the issue's seventh row is about.
let fits03 = Video(key: 30_000, delta: 1500, fps: 15), fits1 = Video(key: 40_000, delta: 2000, fps: 30), low = Video(key: 150_000, delta: 8000, fps: 60)
for (name, hidden) in [("a direct path", 0), ("a relay that hides 64 KB", 65_536)] {
    let slow = Path(rate: mbit(0.3), rtt: 0.38, hidden: hidden)
    let alone = run(slow, fits03, icons: 0, windows: 0), now = run(slow, fits03), was = run(slow, fits03, before: true)
    check("0.3 Mbit/s, a stream that fits, \(name): the first picture after \(f(now.picture)) s, as without icons (\(f(alone.picture))); \(f(was.picture)) before",
          now.picture <= alone.picture + 0.05 && was.picture > 15)
    check("…the picture \(f(median(now.meanwhile))) s late while the icons come (at most \(f(now.meanwhile.max() ?? 0))), \(f(median(was.after.isEmpty ? was.meanwhile : was.after))) before",
          median(now.meanwhile) <= 0.45 && (now.meanwhile.max() ?? 0) <= 2)
    check("…and the windows' own icons are there after \(f(now.windowIcons)) s", now.windowIcons <= 30)
    let one = Path(rate: mbit(1), rtt: 0.38, hidden: hidden)
    let a1 = run(one, fits1, icons: 0, windows: 0), n1 = run(one, fits1), w1 = run(one, fits1, before: true)
    check("1 Mbit/s, a stream that fits, \(name): the picture after \(f(n1.picture)) s (\(f(a1.picture)) without icons, \(f(w1.picture)) before), "
          + "\(f(median(n1.meanwhile))) s late while they come, all after \(f(n1.icons)) s",
          n1.picture <= a1.picture + 0.05 && median(n1.meanwhile) <= 0.3 && n1.icons <= 45)
    let still = run(one, nil)
    check("1 Mbit/s with nothing streaming, \(name): the windows' icons after \(f(still.windowIcons)) s, every one after \(f(still.icons))",
          still.windowIcons <= 12 && still.icons <= 40)
}
let good = Path(rate: mbit(40), rtt: 0.04)
let g = run(good, low), ga = run(good, low, icons: 0, windows: 0)
check("40 Mbit/s at 40 ms: the picture after \(f(g.picture)) s, every icon \(f(g.icons - g.picture)) s after it, no frame later than \(f(g.meanwhile.max() ?? 0)) s",
      g.picture <= ga.picture + 0.02 && g.icons - g.picture <= 1.2 && (g.meanwhile.max() ?? 0) <= 0.12)
let four = Path(rate: mbit(6), rtt: 0.08), fo = run(four, low)
check("6 Mbit/s under a 4 Mbit/s stream: the picture after \(f(fo.picture)) s, every icon after \(f(fo.icons)), the picture \(f(median(fo.meanwhile))) s late meanwhile",
      fo.icons <= 30 && median(fo.meanwhile) <= 0.2)
let pick = run(Path(rate: mbit(0.3), rtt: 0.38), Video(key: 30_000, delta: 1500, fps: 15, pick: 5))
let pickAlone = run(Path(rate: mbit(0.3), rtt: 0.38), Video(key: 30_000, delta: 1500, fps: 15, pick: 5), icons: 0, windows: 0)
check("a pick 5 s after the connection, the icons under way: its picture after \(f(pick.picture)) s, \(f(pick.picture - pickAlone.picture)) s behind one without icons",
      pick.picture - pickAlone.picture <= 1)

// MARK: The wiring, read as text (StreamServer.swift)

let server: String = {
    let path = ProcessInfo.processInfo.environment["SILL_CHECK_SERVER"] ?? "Sources/SillHost/StreamServer.swift"
    guard let t = try? String(contentsOfFile: path, encoding: .utf8) else { print("FAIL cannot read \(path)"); exit(1) }
    return t
}()
/// The text of the function that starts with `head`, to the next line that ends one ("    }").
func body(_ head: String) -> String {
    guard let r = server.range(of: head) else { return "" }
    let rest = server[r.lowerBound...]
    return String(rest[..<(rest.range(of: "\n    }\n")?.upperBound ?? rest.endIndex)])
}
func ordered(_ text: String, _ parts: String...) -> Bool {
    var from = text.startIndex
    for p in parts {
        guard let r = text.range(of: p, range: from..<text.endIndex) else { return false }
        from = r.upperBound
    }
    return true
}
let holds = body("    private func holds(_ item: CatalogHold.Item")
check("wiring: only a device away waits", ordered(holds, "guard client.route.isRemote else { return false }", "client.catalog.hold(item, data"))
check("wiring: a hold starts the look, every CatalogHold.look", ordered(holds, "if catalogTimer == nil", "repeating: CatalogHold.look", "self?.lookAtCatalogs()", "t.resume()", "catalogTimer = t"))
check("wiring: the catalog's messages meet the hold, behind the lock's gate",
      ordered(body("    func send(_ message: StreamMessage, to connection: NWConnection) {"), "lockGate.withholds(kind)", "if let item, holds(item, data, for: client) { return }", "send(data, to: client)"))
check("wiring: …the unlock's too", ordered(body("    func send(each messages:"), "lockGate.withholds(kind)", "if let item, holds(item, data, for: client) { continue }", "send(data, to: client)"))
check("wiring: …and every broadcast, before a message is sent to anyone away",
      ordered(body("    func broadcast(_ message: StreamMessage, picture:"), "lockGate.withholds(message.kind", "let item = CatalogHold.item(message.kind, message.payload)",
              "for client in clients.values where client.connection.state == .ready && !client.evicted {\n                if let item, holds(item, data, for: client) { continue }"))
let look = body("    private func lookAtCatalogs() {")
check("wiring: the lock is asked before anything goes, drops what waits, and has the unlock send the icons again",
      ordered(look, "if lockGate.withholds(.appIcon) || lockGate.withholds(.thumbnail) {", "withheld(client.catalog.drop() ? .appIcon : .thumbnail, for: id)", "continue", "client.catalog.ready("))
check("wiring: the picture's keyframe, awaited and on its way", ordered(look, "awaitsPicture: client.awaitingFirstKeyframe", "keyframeBusy: !client.keyframesInFlight.isEmpty || client.imageBusy",
              "(client.needsKeyframe && !client.awaitingFirstKeyframe && framesGo)", "waiting: client.pendingBytes, reached: reached(client)"))
check("wiring: a round is what its hold says, sent as any message, and noted", ordered(look, "let n = client.catalog.ready(link, now: now)", "for _ in 0..<n { if let data = client.catalog.next() { send(data, to: client) } }",
              "client.catalog.went(end: client.handed, now: now)"))
check("wiring: the look stops with nothing left", ordered(look, "if !waits { catalogTimer?.cancel(); catalogTimer = nil }"))
check("wiring: a device admitted begins its hold, a relay on this Mac known", server.contains("client.catalog = CatalogHold(relayed: client.route.origin == .relay, now: ProcessInfo.processInfo.systemUptime)"))
check("wiring: a new stream's picture comes first again", ordered(body("    func resetForNewStream() {"), "client.awaitingFirstKeyframe = true", "client.catalog.pictureDue(now:"))
check("wiring: the device's report reaches its hold", ordered(server, "if client.route.isRemote {\n                            client.catalog.reported(rttMs: stats.rttMs", "self.onClientStats?(c, stats)"))
check("wiring: what TCP has not had acknowledged, and what the connection has not taken, is not there yet",
      ordered(body("    private func reached(_ client: Client) -> Int? {"), "NWProtocolTCP.definition", "return client.handed - client.pendingBytes - Int(tcp.availableSendBuffer)"))
let handed = server.components(separatedBy: "client.handed += Self.wireBytes(data.count)").count - 1
check("wiring: every message a connection is handed is counted: the tick, the pointer, a file's part, an image, the sound, the rest (\(handed) of 6)", handed == 6)
check("wiring: the list a device is sent orders its icons, in every way a list goes",
      ordered(body("    func sendList(view: StreamMessage"), "listed(client.viewsOffConsole ? view : plain, to: [client])", "send(")
      && ordered(body("    func send(_ message: StreamMessage, to connection: NWConnection) {"), "if kind == .windowList { listed(message, to: [client]) }", "send(data, to: client)")
      && ordered(body("    func broadcastList(view: StreamMessage"), "listed(view, to: ready.filter { $0.viewsOffConsole", "listed(plain, to: ready.filter { !$0.viewsOffConsole", "send(")
      && body("    func broadcast(_ message: StreamMessage, picture:").contains("if message.kind == .windowList { listed(message, to:"))
check("wiring: at home nothing is asked of a list", ordered(body("    private func listed(_ list: StreamMessage"), "devices.filter { $0.route.isRemote }", "guard !away.isEmpty, let l = Wire.decode(WindowList.self"))

print(failures == 0 ? "ALL PASS (\(passes))" : "\(failures) FAILED of \(passes + failures)")
exit(failures == 0 ? 0 : 1)
