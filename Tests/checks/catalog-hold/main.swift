// CatalogHold (Sources/SillHost/CatalogHold.swift): the picture before the icons, for a device away from home (issues
// #427 and #484). What waits and in which order it goes, the picture first, the strip's icons at once behind it, how many of
// the rest at once, whose word is taken for their arrival, the device's reports; then a model of the path (a slow link, a relay that hides its queue, a good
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

var h = H(now: 0)
check("empty: nothing waits, nothing is next", h.isEmpty && h.count == 0 && h.next() == nil)
h.hold(.icon("a"), bytes("a1"), now: 0); h.hold(.icon("b"), bytes("b1"), now: 0); h.hold(.icon("a"), bytes("a2"), now: 0)
check("a newer one takes the older one's place: two wait, the newer icon first, once", h.count == 2 && text(h.next()) == "a2" && text(h.next()) == "b1" && h.next() == nil && h.isEmpty)

func filled(icons: Int, windows: Int, now: Double = 0) -> H {
    var h = H(now: now)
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
var mix = H(now: 0), newest: [String: String] = [:], outOnce = true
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
check("the picture is there: the strip's icons, both", h.ready(idle, now: 0.6) == 2)
h = filled(icons: 10, windows: 2)
check("no picture after \(Int(H.pictureWait)) s (nothing streams): they go meanwhile", h.ready(link(picture: true), now: H.pictureWait) == 2)
h = filled(icons: 10, windows: 2)
h.pictureDue(now: 100)
check("the stream changed: the picture first again, for as long", h.ready(link(picture: true), now: 102.9) == 0 && h.ready(link(picture: true), now: 103) == 2)
h = filled(icons: 10, windows: 2, now: 50)
check("a device's wait counts from its own connection", h.ready(link(picture: true), now: 52.9) == 0 && h.ready(link(picture: true), now: 53) == 2)
h = H(now: 0)
check("nothing waits: nothing to go", h.ready(idle, now: 100) == 0)
h = filled(icons: 10, windows: 2)
check("something of the connection's own waits (over \(H.idleBytes) bytes): nothing goes; at that, it does",
      h.ready(link(waiting: H.idleBytes + 1), now: 0.9) == 0 && h.ready(link(waiting: H.idleBytes), now: 0.9) == 2)
check("the limit is the server's own idle mark, 16 KB", H.idleBytes == 16 * 1024)

/// One device's hold and its connection: what goes at `at` with TCP's word `reached`, noted as the server does.
struct Drive {
    var h: H
    var position = 0
    mutating func look(_ at: Double, reached: Int?, busy: Bool = false) -> Int {
        let n = h.ready(link(busy: busy, reached: reached), now: at)
        for _ in 0..<n { _ = h.next(); position += 6000; h.went(end: position, now: at) }
        return n
    }
    /// What goes at `at` with all that went before arrived.
    mutating func all(_ at: Double) -> Int { look(at, reached: position) }
}

// MARK: The strip's icons at once

var d = Drive(h: filled(icons: 60, windows: 20))
check("the icons of apps with a window in the list go at once behind the picture, \(H.stripAtOnce) at most", d.look(0.5, reached: 0) == H.stripAtOnce && H.stripAtOnce == 16)
check("…and nothing more before the device's first report, but one a second while the strip lacks one",
      (11..<30).allSatisfy { d.all(Double($0) / 20) == 0 } && d.all(1.5) == 1 && d.all(1.55) == 0)
d = Drive(h: filled(icons: 60, windows: 11))
d.h.reported(rttMs: 40, now: 0.2)
check("a dozen windows' go in one look, and nothing else while they are on their way", d.look(0.5, reached: 0) == 11 && (11..<28).allSatisfy { d.look(Double($0) / 20, reached: 0) == 0 })
check("they waited behind each other, which says nothing of the link: no rest once they are there, the next one goes", d.all(1.4) == 1 && d.h.window == 1)
check("…and from it on each tells again: two", d.all(1.45) == 2)
d.h.listed([(id: 99, app: "opened")])
d.h.hold(.icon("opened"), bytes("opened"), now: 1.46)
check("an app opened since goes at once too, in front of all that waits", d.all(1.5) == 1 && d.h.iconsGone + d.h.thumbnailsGone == 15)

// MARK: How many of the rest at once

/// A device that has reported its round trip (seconds), with plenty waiting.
func device(trip: Double? = 0.05, icons: Int = 2000) -> Drive {
    var d = Drive(h: filled(icons: icons, windows: 0))
    if let trip { d.h.reported(rttMs: Int(trip * 1000), now: 0) }
    return d
}
d = device()
var sizes = (0..<8).map { d.all(1 + Double($0) * 0.05) }
check("each that comes back as quickly as the quickest makes room for one more, so twice as many with each round trip, up to \(H.mostAtOnce): \(sizes)", sizes == [1, 2, 4, 8, 16, 32, 32, 32])
d = device()
_ = d.all(1)
check("nothing more while they are on their way", (1..<30).allSatisfy { d.look(1 + Double($0) / 10, reached: 5999) == 0 })
d = device()
for k in 0..<4 { _ = d.all(1 + Double(k) * 0.05) }                 // eight on their way at 1.15
check("those that arrived make room, the rest still count", { var c = d; let n = c.look(1.2, reached: 7 * 6000 + 3 * 6000); return n == 3 * 2 && c.h.window == 11 }())
d = device(trip: 0.4)
sizes = []
for k in 0..<4 { sizes.append(d.look(1 + Double(k) * 0.4, reached: d.position)); for i in 1..<8 { sizes[k] += d.look(1 + Double(k) * 0.4 + Double(i) * 0.05, reached: d.position - 6000 * 100) } }
check("on a longer path they go a look at a time over the round trip, not all at once: \(sizes) in the first four", sizes == [1, 2, 4, 8] && device(trip: 0.4).h.window == 1)
d = device(trip: 0.4)
_ = d.all(1)
let one = d.position
check("…two that may go over 0.4 s are one in each look", d.look(1.4, reached: one) == 1 && d.h.window == 2 && d.look(1.45, reached: one) == 1 && d.look(1.5, reached: one) == 0)

// One that met a queue.
func eight() -> Drive { var d = device(); for k in 0..<4 { _ = d.all(1 + Double(k) * 0.05) }; return d }     // a window of 8, on their way since 1.15
check("the window was 8", eight().h.window == 8)
check("back within \(H.slack) s of the quickest: the window grows", { var c = eight(); _ = c.all(1.15 + 0.05 + 0.19); return c.h.window == 16 }())
check("later than that: half as many, once for all that arrive together", { var c = eight(); _ = c.all(1.15 + 0.05 + 0.21); return c.h.window == 4 }())
check("…and none for as long again as it waited: 0.3 s behind something, 0.3 s of nothing", { var c = eight()
    let at = 1.15 + 0.05 + 0.3; let now = c.all(at), soon = c.look(at + 0.29, reached: c.position), then = c.look(at + 0.31, reached: c.position)
    return now == 0 && soon == 0 && then == 4 }())
check("after that each makes room for half a one", { var c = eight()
    let at = 1.15 + 0.05 + 0.3; _ = c.all(at); _ = c.look(at + 0.31, reached: c.position); _ = c.look(at + 0.36, reached: c.position); return c.h.window == 6 }())
check("the window halves once a round trip, not with each", { var c = eight()
    _ = c.look(1.5, reached: c.position - 6000); let once = c.h.window; _ = c.look(1.55, reached: c.position); return once == 4 && c.h.window == 4 }())
check("never less than one", { var c = device(); for k in 0..<12 { _ = c.all(1 + Double(k) * 2) }; return c.h.window == 1 && c.all(40) == 1 }())
check("one that waited while the look was kept back is timed from TCP's word, not from when the next may go", { var c = device()
    _ = c.all(1); _ = c.look(1.05, reached: c.position, busy: true); _ = c.look(3, reached: c.position); return c.h.window == 2 }())
check("never more than what waits", { var c = device(icons: 3); return (0..<4).map { c.all(1 + Double($0) * 0.05) } == [1, 2, 0, 0] }())

// A path that became slower (a VPN gone from direct to relayed) is judged by its own quickest once the old ones are forgotten.
d = device()
for k in 0..<3 { _ = d.all(1 + Double(k) * 0.05) }
var at = 1.15
for _ in 0..<H.reportsRemembered { d.h.reported(rttMs: 600, now: at); at += 1 }
for _ in 0..<60 { _ = d.all(at); at += 0.65 }
check("a path that became slower is judged by its own quickest within \(H.reportsRemembered) reports and \(H.remembered) of them: the window grows again, to \(d.h.window)", d.h.window >= 8)

// MARK: Whose word

/// The window after the first one was acknowledged `took` seconds after it went, on a path whose reports said `trips`.
func after(trips: [Int], took: Double, at: Double = 2) -> Double {
    var c = Drive(h: filled(icons: 50, windows: 0))
    for (k, t) in trips.enumerated() { c.h.reported(rttMs: t, now: Double(k)) }
    guard c.all(at) == 1 else { return -1 }
    _ = c.all(at + took)
    return c.h.window
}
check("TCP's word after the device's own round trip is taken (380 ms: after 0.4 s)", after(trips: [380, 390], took: 0.4) == 2)
check("…and after half of it, but no sooner: a relay's nearer by, which queues in front of the slow link",
      after(trips: [380, 390], took: 0.2) == 2 && after(trips: [380, 390], took: 0.18) == 1 && after(trips: [380, 390], took: 0.05) == 1)
check("a short round trip: the next look's word is the device's (40 ms: 0.05 s)", after(trips: [40], took: 0.05) == 2)
d = Drive(h: filled(icons: 50, windows: 0))
check("before the device's first report none of the rest goes, whoever answers", (0..<59).allSatisfy { d.all(Double($0) / 20) == 0 })
d.h.reported(rttMs: 45, now: 2.95)
check("…and then they do", d.all(2.96) == 1)
d = Drive(h: filled(icons: 50, windows: 0))
check("a device that never reports is waited for \(Int(H.reportsWithin)) s, with one after \(Int(H.mostWait)) s as on any link that gives no word",
      d.all(3) == 1 && d.all(3.05) == 0 && d.all(H.reportsWithin - 0.1) == 0 && d.all(H.reportsWithin) == 2)

// MARK: The reports

/// A hold whose first one a relay acknowledged at once, on a path of 380 ms: only the reports let the next go.
func relayed(at: Double = 1) -> Drive {
    var c = Drive(h: filled(icons: 200, windows: 0))
    c.h.reported(rttMs: 380, now: 0)
    _ = c.all(at); _ = c.all(at + 0.05)
    return c
}
d = relayed()
check("what a relay took waits for the device's report", d.position == 6000 && (1..<29).allSatisfy { d.all(1.05 + Double($0) / 10) == 0 })
d = relayed()
d.h.reported(rttMs: 390, now: 1.5)
check("a report that came too soon to speak of it judges nothing", d.h.window == 1 && d.all(1.6) == 0)
d.h.reported(rttMs: 390, now: 2.5)
check("the next one does: fine, and twice as many", d.h.window == 2 && d.all(2.6) == 1 && d.all(2.65) == 1 && d.all(2.7) == 0)
d = relayed()
d.h.reported(rttMs: 380 + Int(H.lateBy * 1000), now: 2.5)
check("a round trip \(H.lateBy) s over the lowest is still fine", d.h.window == 2 && !d.h.late)
d = relayed()
d.h.reported(rttMs: 380 + Int(H.lateBy * 1000) + 1, now: 2.5)
check("over that, something waits in front of the device: nothing goes", d.h.late && d.all(2.6) == 0 && d.all(3.4) == 0)
d.h.reported(rttMs: 400, now: 3.5)
check("…until it reports one that is not late: the next, no more than before", !d.h.late && d.h.window == 1 && d.all(3.6) == 1)
d = relayed()
d.h.reported(rttMs: -1, now: 2.5)
check("a second without an answer: every one waits behind something: nothing goes", d.h.late && d.all(2.6) == 0)
check("a late report halves the window once, however long it stays late", { var c = eight()
    c.h.reported(rttMs: 900, now: 1.3); let once = c.h.window; for k in 2..<6 { c.h.reported(rttMs: k == 4 ? -1 : 900, now: Double(k)) }
    return once == 4 && c.h.window == 4 }())
check("late: TCP's word alone lets nothing go", { var c = eight(); c.h.reported(rttMs: 900, now: 1.18); return c.all(1.2) == 0 && c.all(1.9) == 0 }())
d = device(trip: nil)
for k in 0..<H.reportsRemembered { d.h.reported(rttMs: k == 0 ? 20 : 400, now: Double(k)) }
check("a path that became slower is late at first", d.h.late)
d.h.reported(rttMs: 400, now: 21)
check("…and judged by its own lowest once the old one is forgotten (\(H.reportsRemembered) reports)", !d.h.late)
d = Drive(h: filled(icons: 50, windows: 0))
d.h.reported(rttMs: 380, now: 0)
check("TCP that says nothing: the reports judge", d.look(1, reached: nil) == 1 && d.look(1.5, reached: nil) == 0 && { d.h.reported(rttMs: 380, now: 2.5); return d.look(2.6, reached: nil) == 1 && d.h.window == 2 }())
d = Drive(h: filled(icons: 50, windows: 0))
d.h.reported(rttMs: 380, now: 0)
_ = d.look(1, reached: 0)
d.h.reported(rttMs: 380, now: 2.5)
check("a fine report is no word for one TCP says is still on its way", d.look(2.6, reached: 100) == 0 && d.h.window == 1)

// MARK: A link that never rests

h = filled(icons: 50, windows: 0)
check("a link that never rests: one goes after \(Int(H.mostWait)) s, whatever waits in front",
      h.ready(link(busy: true, waiting: 1 << 20), now: H.mostWait - 0.1) == 0 && h.ready(link(busy: true, waiting: 1 << 20), now: H.mostWait) == 1)
_ = h.next(); h.went(end: 6000, now: H.mostWait)
check("…then none for as long again", h.ready(link(busy: true, waiting: 1 << 20, reached: 6000), now: H.mostWait * 2 - 0.1) == 0
      && h.ready(link(busy: true, waiting: 1 << 20, reached: 6000), now: H.mostWait * 2) == 1)
h = filled(icons: 50, windows: 3)
var went: [Double] = []
for step in 0..<200 {
    let now = Double(step) / 20, gone = (h.iconsGone + h.thumbnailsGone) * 6000
    if h.ready(link(busy: true, waiting: 1 << 20, reached: gone), now: now) == 1 { _ = h.next(); went.append(now); h.went(end: gone + 6000, now: now) }
}
check("…the icons of apps with a window in the list one a second, then the others: \(went)", went == [1, 2, 3, 6, 9])
h = H(now: 0)
h.hold(.icon("a"), bytes("a"), now: 100)
check("…counted from when something began to wait, not from the connection", h.ready(link(busy: true), now: 102.9) == 0 && h.ready(link(busy: true), now: 103) == 1)
h = filled(icons: 50, windows: 0)
h.pictureDue(now: 14)
check("…and never before the stream's first picture", h.ready(link(picture: true), now: 15) == 0)

// MARK: At home, the link tried first

func mbit(_ m: Double) -> Double { m * 1e6 / 8 }
func f(_ x: Double) -> String { x == .infinity ? "never" : String(format: "%.2f", x) }
/// A device at home whose link gives back what it was handed after `rtt` and at `rate` bytes a second, the lists (30 KB) ahead
/// of everything; what went, and when.
func atHome(icons: Int = 119, windows: Int = 11, rate: Double, rtt: Double, looks: Int = 200, busyUntil: Double = 0) -> (h: H, went: [(t: Double, n: Int)]) {
    var h = H(now: 0, home: true)
    h.listed((0..<windows).map { (id: UInt32($0), app: "app\($0)") })
    for i in (0..<icons).reversed() { h.hold(.icon("app\(i)"), Data(count: 6000), now: 0) }
    for w in 0..<windows { h.hold(.thumbnail(UInt32(w)), Data(count: 8000), now: 0) }
    var put = 30_000.0, served = 0.0, history: [Double] = [], went: [(t: Double, n: Int)] = []
    for k in 0..<looks {
        let t = Double(k) * H.lookTrying
        served = min(put, served + rate * H.lookTrying); history.append(served)
        let back = k - Int(rtt / H.lookTrying)
        let n = h.ready(link(picture: true, busy: t < busyUntil, reached: back >= 0 ? Int(history[back]) : 0), now: t)
        if n > 0 { went.append((t, n)) }
        for _ in 0..<n { put += Double(h.next()?.count ?? 0); h.went(end: Int(put), now: t) }
    }
    return (h, went)
}
check("away nothing is tried: the picture first from the start", H(now: 0).pace == .paced && H(now: 0, home: true).pace == .trying)
let wifi = atHome(rate: mbit(300), rtt: 0.005), cableHome = atHome(rate: mbit(5000), rtt: 0.001), busyWiFi = atHome(rate: mbit(60), rtt: 0.03)
check("home, 300 Mbit/s: a few, then all the rest \(f(wifi.went.last!.t)) s after the first (\(wifi.went.map(\.n))), and from then on nothing waits",
      wifi.h.pace == .open && wifi.h.isEmpty && wifi.went.first!.n == H.tryFirst && wifi.went.last!.t <= 0.05)
check("home, a cable: the same within \(f(cableHome.went.last!.t)) s", cableHome.h.pace == .open && cableHome.went.last!.t <= 0.03)
check("home, 60 Mbit/s and 30 ms: within \(f(busyWiFi.went.last!.t)) s (\(busyWiFi.went.map(\.n)))", busyWiFi.h.pace == .open && busyWiFi.went.last!.t <= 0.25)
for m in [0.5, 1.0] {
    let weak = atHome(rate: mbit(m), rtt: 0.04)
    check("home, \(m) Mbit/s: \(H.tryFirst) go, and the rest wait for the picture (\(weak.went.map(\.n)))", weak.h.pace == .paced && weak.went.map(\.n) == [H.tryFirst])
}
let two = atHome(rate: mbit(2), rtt: 0.04)
check("home, 2 Mbit/s: the same (\(two.went.map(\.n)))", two.h.pace == .paced && two.went.map(\.n) == [H.tryFirst])
let twenty = atHome(rate: mbit(20), rtt: 0.01)
check("home, 20 Mbit/s: all went within \(f(twenty.went.last!.t)) s (\(twenty.went.map(\.n)))", twenty.h.pace == .open && twenty.h.isEmpty && twenty.went.last!.t <= 0.2)
let eightMbit = atHome(rate: mbit(8), rtt: 0.02)
check("home, 8 Mbit/s: \(eightMbit.went.map(\.n)) go before it is known for no good one, a fifth of a second of it", eightMbit.h.pace == .paced && (H.tryFirst...34).contains(eightMbit.went.map(\.n).reduce(0, +)))
h = H(now: 0, home: true)
for i in 0..<50 { h.hold(.icon("app\(i)"), Data(count: 6000), now: 0) }
check("home, TCP says nothing of what arrived: all at once, as ever", h.ready(link(picture: true, reached: nil), now: 0) == 50 && h.pace == .open)
h = H(now: 0, home: true)
for i in 0..<50 { h.hold(.icon("app\(i)"), Data(count: 6000), now: 0) }
check("home, a keyframe on its way: nothing is tried beside it", h.ready(link(busy: true), now: 0.5) == 0 && h.ready(link(waiting: H.idleBytes + 1), now: 0.5) == 0 && h.pace == .trying)
check("…for \(Int(H.tryFor)) s, then the rules for a weak link", h.ready(link(busy: true), now: 0.99) == 0 && h.pace == .trying && h.ready(link(busy: true), now: 1) == 0 && h.pace == .paced)
h = H(now: 0, home: true)
for i in 0..<50 { h.hold(.icon("app\(i)"), Data(count: 6000), now: 0) }
for _ in 0..<h.ready(link(reached: 0), now: 0) { _ = h.next(); h.went(end: 24_000, now: 0) }
check("home, the first few not there after 0.12 s: still open; after 0.125 s a weak link", h.ready(link(reached: 23_999), now: 0.12) == 0 && h.pace == .trying
      && h.ready(link(picture: true, reached: 23_999), now: 0.125) == 0 && h.pace == .paced)
h = H(now: 0, home: true)
for i in 0..<50 { h.hold(.icon("app\(i)"), Data(count: 6000), now: 0) }
for _ in 0..<h.ready(link(reached: 0), now: 0) { _ = h.next(); h.went(end: 24_000, now: 0) }
check("home, there after 0.12 s, no good link by its rate: twice as many", h.ready(link(reached: 24_000), now: 0.12) == 2 * H.tryFirst && h.pace == .trying)
h = H(now: 0, home: true)
for i in 0..<50 { h.hold(.icon("app\(i)"), Data(count: 30_000), now: 0) }
for _ in 0..<h.ready(link(reached: 0), now: 0) { _ = h.next(); h.went(end: 120_000, now: 0) }
var weakStrip = atHome(icons: 60, windows: 20, rate: mbit(1), rtt: 0.04).h
check("home, a weak link: before the picture nothing; its keyframe handed over, the strip's other icons right behind it, 16 with the first four, though the link does not rest",
      weakStrip.ready(link(picture: true, reached: nil), now: 2.5) == 0 && weakStrip.ready(link(busy: true, waiting: 1 << 20, reached: nil), now: 2.55) == H.stripAtOnce - H.tryFirst)
for _ in 0..<(H.stripAtOnce - H.tryFirst) { _ = weakStrip.next(); weakStrip.went(end: 200_000, now: 2.55) }
check("…and then no more beside it", weakStrip.ready(link(busy: true, waiting: 1 << 20, reached: nil), now: 2.6) == 0)
var brisk = h
check("home, 120 KB there within 43 ms, so the other 1.4 MB within half a second: a good link, all 46 at once", brisk.ready(link(reached: 120_000), now: 0.043) == 46 && brisk.pace == .open)
check("…within 44 ms, so not quite: twice as many", h.ready(link(reached: 120_000), now: 0.044) == 8 && h.pace == .trying)

// MARK: The log's line

h = filled(icons: 3, windows: 2)
for _ in 0..<4 { _ = h.next() }
check("the last icon has gone while a thumbnail waits: the line is due", !h.iconsWait && h.iconsGone == 3 && !h.isEmpty)
check("the line: \(H.line(h, endpoint: "100.64.0.7:52114", after: 6.24))",
      H.line(h, endpoint: "100.64.0.7:52114", after: 6.24) == "Catalog → 100.64.0.7:52114: the last of 3 icons went 6.2 s after it connected.")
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
    var h = H(now: 0)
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
                for _ in 0..<n {
                    guard let d = h.next() else { break }
                    let what = text(d)
                    send(what.hasPrefix("t") ? 8000 : 6000, what.hasPrefix("t") ? "thumb" : "icon \(what)", t)
                    h.went(end: Int(put), now: t)
                }
            }
        }
        t += dt
    }
    return out
}

// A stream that fits, with room to spare for the icons: what the issue's seventh row is about.
let fits03 = Video(key: 30_000, delta: 1500, fps: 15), fits1 = Video(key: 40_000, delta: 2000, fps: 30), low = Video(key: 150_000, delta: 8000, fps: 60)
for (name, hidden) in [("a direct path", 0), ("a relay that hides 64 KB", 65_536), ("one that hides 400 KB, as this Mac's loopback does", 400_000)] {
    let slow = Path(rate: mbit(0.3), rtt: 0.38, hidden: hidden)
    let alone = run(slow, fits03, icons: 0, windows: 0), now = run(slow, fits03), was = run(slow, fits03, before: true)
    check("0.3 Mbit/s, a stream that fits, \(name): the first picture after \(f(now.picture)) s, as without icons (\(f(alone.picture))); \(f(was.picture)) before",
          now.picture <= alone.picture + 0.05 && was.picture > 15)
    check("…the picture \(f(median(now.meanwhile))) s late while the icons come (at most \(f(now.meanwhile.max() ?? 0))), \(f(median(was.after.isEmpty ? was.meanwhile : was.after))) before",
          median(now.meanwhile) <= (hidden == 0 ? 0.5 : 0.65) && (now.meanwhile.max() ?? 0) <= 3)
    check("…and the windows' own icons are there after \(f(now.windowIcons)) s", now.windowIcons <= now.picture + 2)
    let one = Path(rate: mbit(1), rtt: 0.38, hidden: hidden)
    let a1 = run(one, fits1, icons: 0, windows: 0), n1 = run(one, fits1), w1 = run(one, fits1, before: true)
    check("1 Mbit/s, a stream that fits, \(name): the picture after \(f(n1.picture)) s (\(f(a1.picture)) without icons, \(f(w1.picture)) before), "
          + "\(f(median(n1.meanwhile))) s late while they come, the windows' after \(f(n1.windowIcons)) s, all after \(f(n1.icons))",
          n1.picture <= a1.picture + 0.05 && median(n1.meanwhile) <= 0.3 && n1.windowIcons <= n1.picture + 0.7 && n1.icons <= 55)
    let full = run(one, Video(key: 150_000, delta: 2500, fps: 60))
    check("1 Mbit/s under a stream half as big again, \(name): the picture after \(f(full.picture)) s, the windows' icons right behind it, after \(f(full.windowIcons))",
          full.windowIcons <= full.picture + 0.7)
    let still = run(one, nil)
    check("1 Mbit/s with nothing streaming, \(name): the windows' icons after \(f(still.windowIcons)) s, every one after \(f(still.icons))",
          still.windowIcons <= H.pictureWait + 1 && still.icons <= 40)
}
let good = Path(rate: mbit(40), rtt: 0.04)
let g = run(good, low), ga = run(good, low, icons: 0, windows: 0)
check("40 Mbit/s at 40 ms: the picture after \(f(g.picture)) s, the windows' icons \(f(g.windowIcons - g.picture)) s after it, every one \(f(g.icons - g.picture)), no frame later than \(f(g.meanwhile.max() ?? 0)) s",
      g.picture <= ga.picture + 0.02 && g.windowIcons - g.picture <= 0.1 && g.icons - g.picture <= 1.4 && (g.meanwhile.max() ?? 0) <= 0.12)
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
check("wiring: nothing waits on a link that has shown itself good", ordered(holds, "guard client.catalog.pace != .open else { return false }", "client.catalog.hold(item, data"))
check("wiring: a hold starts the look, quick while a link is tried", ordered(holds, "if catalogTimer == nil", "catalogLook = client.catalog.pace == .trying ? CatalogHold.lookTrying : CatalogHold.look",
              "repeating: catalogLook", "self?.lookAtCatalogs()", "t.resume()", "catalogTimer = t"))
check("wiring: the catalog's messages meet the hold, behind the lock's gate",
      ordered(body("    func send(_ message: StreamMessage, to connection: NWConnection) {"), "lockGate.withholds(kind)", "if let item, holds(item, data, for: client) { return }", "send(data, to: client)"))
check("wiring: …the unlock's too", ordered(body("    func send(each messages:"), "lockGate.withholds(kind)", "if let item, holds(item, data, for: client) { continue }", "send(data, to: client)"))
// A broadcast's body is `pass` since a device can ask for fewer frames (DevicePace): every message goes through it, and so does the one
// frame kept for a single device. The rules read it there (they read `broadcast` itself until then, and GitHub's check of the fifth wave
// failed on that, 2026-12-28).
let pass = body("    private func pass(_ message: StreamMessage, _ data: Data, picture:")
check("wiring: …and every broadcast, before a message is sent to anyone away",
      ordered(body("    func broadcast(_ message: StreamMessage, picture:"), "self.pass(message, data, picture: picture, hdr: hdr, note: note, only: nil)")
      && ordered(pass, "lockGate.withholds(message.kind", "let item = CatalogHold.item(message.kind, message.payload)",
              "for (id, client) in clients where client.connection.state == .ready && !client.evicted && (only == nil || only == id) {\n                if let item, holds(item, data, for: client) { continue }"))
let look = body("    private func lookAtCatalogs() {")
check("wiring: the lock is asked before anything goes, drops what waits, and has the unlock send the icons again",
      ordered(look, "if lockGate.withholds(.appIcon) || lockGate.withholds(.thumbnail) {", "withheld(client.catalog.drop() ? .appIcon : .thumbnail, for: id)", "continue", "client.catalog.ready("))
check("wiring: the picture's keyframe, awaited and on its way", ordered(look, "awaitsPicture: client.awaitingFirstKeyframe", "keyframeBusy: !client.keyframesInFlight.isEmpty || client.homePacing.keyframesInFlight > 0 || client.imageBusy",
              "(client.needsKeyframe && !client.awaitingFirstKeyframe && framesGo)", "waiting: client.pendingBytes, reached: reached(client)"))
check("wiring: as many go as the hold says, sent as any message, each noted", ordered(look, "let n = client.catalog.ready(link, now: now)", "for _ in 0..<n {", "client.catalog.next()", "send(data, to: client, held: client.catalog.pace == .paced)",
              "client.catalog.went(end: client.handed, now: now)"))
check("wiring: at home no frame is dropped for one that waited here", server.contains("inflight: client.inflight - client.catalogInflight,\n")
      && ordered(server, "private func send(_ data: Data, to client: Client, isFrame: Bool = false", "if held { client.catalogInflight += 1 }", "client.inflight -= 1\n            if held { client.catalogInflight -= 1 }"))
check("wiring: the log's line comes once, with the last icon, on no good link at home", ordered(look, "client.catalog.went(", "if !client.catalog.iconsWait, !client.catalogSaid, client.catalog.iconsGone > 0, client.catalog.pace == .paced {",
              "client.catalogSaid = true", "CatalogHold.line("))
check("wiring: the look stops with nothing left", ordered(look, "if !waits { catalogTimer?.cancel(); catalogTimer = nil; return }"))
check("wiring: …and slows down once no link is tried any more", ordered(look, "$0.catalog.pace == .trying && !$0.catalog.isEmpty } ? CatalogHold.lookTrying : CatalogHold.look",
              "guard every != catalogLook else { return }", "catalogLook = every", "catalogTimer?.schedule(deadline: .now() + every, repeating: every"))
check("wiring: a device admitted begins its hold", ordered(body("    private func register(_ client: Client) -> Bool {"), "client.catalog = CatalogHold(now: ProcessInfo.processInfo.systemUptime, home: !client.route.isRemote)", "clients[ObjectIdentifier(client.connection)] = client"))
check("wiring: a new stream's picture comes first again", ordered(body("    func resetForNewStream() {"), "client.awaitingFirstKeyframe = true", "client.catalog.pictureDue(now:"))
check("wiring: the device's report reaches its hold", ordered(server, "                        client.catalog.reported(rttMs: stats.rttMs", "self.onClientStats?(c, stats)"))
check("wiring: what TCP has not had acknowledged, and what the connection has not taken, is not there yet",
      ordered(body("    private func reached(_ client: Client) -> Int? {"), "NWProtocolTCP.definition", "return client.handed - client.pendingBytes - Int(tcp.availableSendBuffer)"))
let handed = server.components(separatedBy: "client.handed += Self.wireBytes(data.count)").count - 1
check("wiring: every message a connection is handed is counted: the tick, the pointer, a file's part, an image, the sound, the rest (\(handed) of 6)", handed == 6)
check("wiring: …a Connection Test's padding too", ordered(body("    private func pumpTest("), "client.handed += Self.wireBytes(count)", "client.send(content: b.piece"))
check("wiring: nothing goes while a Connection Test measures the connection", ordered(look, "!client.evicted, !client.testHolds else { continue }", "client.catalog.ready("))
check("wiring: the keyframe a picture comes back with is due before any frame goes (the device took none, DeviceTakes)",
      ordered(look, "let framesGo = lastFrameAt.map { now - $0 < FileFlow.keyframeWait } ?? false\n                || now - client.pictureBackAt < CatalogHold.pictureWait\n", "client.catalog.ready("))
check("wiring: the list a device is sent orders its icons, in every way a list goes",
      ordered(body("    func sendList(view: StreamMessage"), "listed(client.viewsOffConsole ? view : plain, to: [client])", "send(")
      && ordered(body("    func send(_ message: StreamMessage, to connection: NWConnection) {"), "if kind == .windowList { listed(message, to: [client]) }", "send(data, to: client)")
      && ordered(body("    func broadcastList(view: StreamMessage"), "listed(view, to: ready.filter { $0.viewsOffConsole", "listed(plain, to: ready.filter { !$0.viewsOffConsole", "send(")
      && pass.contains("if message.kind == .windowList { listed(message, to:"))
check("wiring: on a good link at home nothing is asked of a list", ordered(body("    private func listed(_ list: StreamMessage"), "devices.filter { $0.catalog.pace != .open }", "guard !holding.isEmpty, let l = Wire.decode(WindowList.self"))

print(failures == 0 ? "ALL PASS (\(passes))" : "\(failures) FAILED of \(passes + failures)")
exit(failures == 0 ? 0 : 1)
