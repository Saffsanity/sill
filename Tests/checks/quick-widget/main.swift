// What Sill's widgets and its button show and open (QuickWidget): Tests/checks/quick-widget/README.md.
import Foundation

typealias Q = QuickOpen
typealias W = QuickWidget
var passes = 0, fails = 0
func check(_ ok: Bool, _ name: String) {
    if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") }
}

let pass = String(repeating: "ab", count: 32)
func id(_ n: Int) -> String { String(format: "%016d", n) }
func app(_ s: String) -> Q.App { .init(id: "com.\(s)", name: s.uppercased()) }
let (a, b, c, d, e) = (app("a"), app("b"), app("c"), app("d"), app("e"))
let mini = Q.Mac(id: id(1), name: "Mac mini", kind: "macmini", favorites: [a, b, c], recent: [d, b, e])
let book = Q.Mac(id: id(2), name: "Book", kind: "macbookair", favorites: [], recent: [c])
let bare = Q.Mac(id: id(3), name: "Den", kind: nil)
let more = (4...6).map { Q.Mac(id: id($0), name: "M\($0)", kind: "imac") }
let shelf = Q.shelf(pass: pass, macs: [mini, book, bare] + more, last: id(2))!
let empty = Q.shelf(pass: pass, macs: [], last: nil)!

// MARK: Which Mac
check(W.mac(id(3), on: shelf) == bare, "the Mac chosen")
check(W.mac(nil, on: shelf) == book, "until one is chosen, the one used last")
var fresh = shelf; fresh.last = nil
check(W.mac(nil, on: fresh) == mini, "none used yet: the first paired")
check(W.mac(id(9), on: shelf) == nil, "one chosen and forgotten is none, never another in its place")
check(W.mac(nil, on: empty) == nil && W.mac(nil, on: nil) == nil && W.mac(id(1), on: nil) == nil, "no Mac, no shelf")

// MARK: Which apps
check(W.apps(mini, .favorites, atMost: 4) == [a, b, c, d], "Favorites: in their order, then the ones used last, none twice")
check(W.apps(mini, .recent, atMost: 4) == [d, b, e, a], "Used Last: the latest first, then the favorites, none twice")
check(W.apps(mini, .favorites, atMost: 2) == [a, b] && W.apps(mini, .recent, atMost: 2) == [d, b], "two")
check(W.apps(book, .favorites, atMost: 4) == [c] && W.apps(bare, .recent, atMost: 4).isEmpty, "what there is, and no more")
check(W.Apps.allCases.map(\.rawValue) == ["favorites", "recent"], "the two choices")

// MARK: What opens
let places: [W.Place] = [.desktop, .virtualDesktop, .lastWindow, .app(id: a.id, name: "Notes: mine")]
for place in places { check(W.Place(id: place.id) == place, "kept by iOS and read back: \(place.id)") }
check(Set(places.map(\.id)).count == 4, "each its own")
check(places.prefix(3).map(\.id) == ["desktop", "virtual", "last"], "the places' words, never renamed")
for bad in ["", "Desktop", "app", "app:com.a", "app:no id:X", "app::X", "win:com.a:X"] { check(W.Place(id: bad) == nil, "no place: \(bad)") }
check(W.Place(id: "app:com.a:") == .app(id: "com.a", name: "com.a"), "an app without a name shows its ID")
check(W.Place(id: "app:com.a:\n") == .app(id: "com.a", name: "com.a"), "nor a name of nothing")
// Sill for Mac itself, offered until 2026-12-27: a widget set to it is its Mac's Desktop now, in its words and by its tap.
let sillSet = W.Place(id: "app:me.saffer.sill.mac:Sill")
check(sillSet == .desktop && W.face(mini, sillSet!) == W.face(mini, .desktop) && W.request(word: "\(id(1))/app:me.saffer.sill.mac:Sill")?.target == .desktop, "set to Sill: the Desktop")
check(places.map(\.title) == ["Desktop", "Virtual Desktop", "Last Window", "Notes: mine"], "their titles")
check(places.map(\.target) == [.desktop, .virtualDesktop, .lastWindow, .app("com.a")], "what each opens")
check(W.places(on: nil) == [.desktop, .virtualDesktop, .lastWindow], "offered without a Mac")
check(W.places(on: mini).map(\.id) == ["desktop", "virtual", "last", "app:com.a:A", "app:com.b:B", "app:com.c:C", "app:com.d:D", "app:com.e:E"], "offered on a Mac: its apps too, once each")

// MARK: The square one, the Lock Screen's and the button
let face = W.face(mini, .desktop)
check(face == .init(symbol: "macmini.gen3", name: "Mac mini", detail: "Desktop", mark: .none, request: .init(macID: id(1), target: .desktop)), "a Mac on its Desktop: no mark")
check(face.spoken == "Mac mini, Desktop", "as VoiceOver reads it")
check(W.face(book, .virtualDesktop) == .init(symbol: "macbook.gen2", name: "Book", detail: "Virtual Desktop", mark: .symbol("rectangle.dashed"), request: .init(macID: id(2), target: .virtualDesktop)),
      "the Virtual Desktop: the Mac still, and its mark")
check(W.face(mini, .lastWindow).mark == .symbol("macwindow") && W.face(mini, .lastWindow).symbol == "macmini.gen3", "the last window: the Mac still, and its mark")
let old = W.Place.app(id: "com.a", name: "Old Name")
check(W.face(mini, old).detail == "A" && W.face(mini, old).mark == .app(a) && W.face(mini, old).request?.target == .app("com.a"), "an app: named as the shelf has it now")
check(W.face(bare, old).detail == "Old Name" && W.face(bare, old).mark == .app(.init(id: "com.a", name: "Old Name")), "one no longer on the shelf keeps its name")
check(W.face(bare, .desktop).symbol == MacIcon.unknown, "a Mac that has not said its kind is no particular Mac")
check(places.allSatisfy { W.face(nil, $0) == W.pair } && W.pair.request == nil && W.pair.detail == "Pair a Mac", "no such Mac: pair one, and a tap opens Sill alone")
check(W.waiting.request == nil && W.waiting != W.pair && W.waiting.symbol == MacIcon.unknown, "a shelf not readable yet says nothing of having no Mac")

// MARK: The wide ones
let apps = W.apps(on: mini, .favorites)
check(apps.head == face && apps.hint == nil && apps.tiles.map(\.title) == ["A", "B", "C", "D"], "a Mac and its apps: four")
check(apps.tiles.map(\.request.target) == [.app("com.a"), .app("com.b"), .app("com.c"), .app("com.d")] && apps.tiles.allSatisfy { $0.request.macID == id(1) }, "each opens its app, on that Mac")
check(apps.tiles[0].picture == .app(a) && apps.tiles[0].spoken == "A on Mac mini", "its icon, and what VoiceOver says")
check(W.apps(on: mini, .recent).tiles.map(\.title) == ["D", "B", "E", "A"], "Used Last")
check(W.apps(on: bare, .recent).tiles.isEmpty && W.apps(on: bare, .recent).hint == "Apps you open on this Mac will show here." && W.apps(on: bare, .recent).head.request != nil,
      "before any app is known: said so, and it still opens")
let first = W.places(on: mini, .recent)
check(first.tiles.map(\.title) == ["Desktop", "Virtual", "D", "B"] && first.hint == nil && first.head == face, "places first: the two, then two apps")
check(first.tiles.map(\.picture).prefix(2) == [.symbol("macmini.gen3"), .symbol("rectangle.dashed")], "its Desktop is drawn as the Mac itself")
check(first.tiles.map(\.request.target) == [.desktop, .virtualDesktop, .app("com.d"), .app("com.b")] && first.tiles.allSatisfy { $0.request.macID == id(1) }, "what each opens")
check(first.tiles[1].spoken == "Virtual Desktop on Mac mini", "its whole name to VoiceOver")
check(W.places(on: bare, .favorites).tiles.count == 2, "places first with no apps: the two places")
for row in [W.apps(on: nil, .favorites), W.places(on: nil, .recent)] { check(row.head == W.pair && row.tiles.isEmpty && row.hint != nil, "no Mac: pair one") }

// MARK: Several Macs
check(W.macs([], on: shelf).map(\.name) == ["Mac mini", "Book", "Den", "M4"], "until any is chosen, the first four")
check(W.macs([id(3), id(1)], on: shelf).map(\.name) == ["Den", "Mac mini"], "the chosen, in their order")
check(W.macs([id(3), id(3), id(9), id(1)], on: shelf).map(\.name) == ["Den", "Mac mini"], "each once, a forgotten one gone")
check(W.macs((1...6).map(id), on: shelf).count == 4, "four at most")
check(W.macs([id(9)], on: shelf).isEmpty && W.macs([], on: empty).isEmpty && W.macs([], on: nil).isEmpty, "none left: none shown, never others in their place")
check(W.macs([], on: shelf).map(\.symbol) == ["macmini.gen3", "macbook.gen2", MacIcon.unknown, "desktopcomputer"] && W.macs([], on: shelf).allSatisfy { $0.request?.target == .desktop }, "each its own kind, each on its Desktop")

// MARK: A tap, read by the app
let taps = apps.tiles.map(\.request) + first.tiles.map(\.request) + W.macs([], on: shelf).compactMap(\.request) + places.compactMap { W.face(mini, $0).request }
check(taps.count == 16 && taps.allSatisfy { r in W.link(r, on: shelf).flatMap { Q.request(from: $0, pass: pass) } == r }, "every tap's link is read back as what was shown")
check(W.link(nil, on: shelf) == nil && W.link(taps[0], on: nil) == nil, "no Mac, no link; no shelf, no link")
check(W.link(taps[0], on: shelf).flatMap { Q.request(from: $0, pass: String(repeating: "cd", count: 32)) } == nil, "another device's pass opens nothing")

// MARK: A tap on the wide one, to the Mac (Noah, 2026-12-27: "it just opened up Sill, but it didn't open Chrome")
typealias P = QuickOpenPolicy
let chrome = Q.App(id: "com.google.Chrome", name: "Google Chrome"), photos = Q.App(id: "com.apple.Photos", name: "Photos")
let his = Q.shelf(pass: pass, macs: [.init(id: id(1), name: "Mac", kind: "macbookpro", favorites: [chrome, photos, a, b])], last: id(1))!
let four = W.apps(on: his.macs[0], .favorites), two = W.places(on: his.macs[0], .favorites)
let start = "sill://open?mac=\(id(1))&show=", end = "&pass=\(pass)"
let written = four.tiles.map { W.link($0.request, on: his)?.absoluteString ?? "none" }
check(written == ["com.google.Chrome", "com.apple.Photos", "com.a", "com.b"].map { "\(start)app&app=\($0)\(end)" }, "the links of its four apps")
let whole = W.link(four.head.request, on: his)?.absoluteString
check(whole == "\(start)desktop\(end)", "the link of all the rest of it: the Desktop's")

enum From { case closed, here, otherMac }
/// What the Mac is asked for after a tap on this link: the link read by the app, the Mac gone to, then its lists as they come.
func asked(_ link: String?, _ from: From) -> [P.Action]? {
    guard let url = link.flatMap({ URL(string: $0) }), let r = Q.request(from: url, pass: his.pass) else { return nil }
    let begin = P.begin(usable: true, pairing: false, connected: from != .closed, session: from == .here ? id(1) : from == .otherMac ? id(2) : nil, macID: r.macID)
    let window = P.Window(id: 7, app: chrome.id, title: "A page")
    var showing = P.Showing.nothing, stop = 1, at = 1.0, did: [P.Action] = [], next: P.Pending?
    switch begin {
    case .nothing: return nil
    case .here: showing = .desktop; next = P.heard(P.here(r.target, macID: r.macID, since: 0), sent: 0.5)
    case .connect, .leaveFirst:
        guard (begin == .leaveFirst) == (from == .otherMac) else { return nil }
        next = P.Pending(target: r.target, macID: r.macID, since: 0)
        next?.dialled = P.row([(macID: id(1), remote: false, pinned: true)], macID: r.macID) == 0
        if next?.dialled != true { return nil }
    }
    // Nothing streams at the first list, and the device asks for the Desktop by itself; then the Desktop does.
    for _ in 0..<8 {
        guard let p = next else { break }
        let (action, after) = P.decide(p, list: .init(showing: showing, windows: [window], stops: 3, stop: stop, virtual: 3), last: nil, now: at)
        if action != .none { did.append(action) }
        if action == .step { stop = stop % 3 + 1 }
        next = after; showing = .desktop; at += 1
    }
    return next == nil ? did : nil
}
for (from, word) in [(From.closed, "Sill closed"), (.here, "Sill connected to that Mac"), (.otherMac, "Sill connected to another Mac")] {
    check(asked(written[0], from) == [.pick(7)], "\(word): Chrome's link brings Chrome's window")
    check(asked(written[1], from) == [.open(photos.id)], "\(word): Photos' link opens Photos, which has no window")
    check(asked(W.link(two.tiles[0].request, on: his)?.absoluteString, from) == [], "\(word): the Desktop's link: the Desktop that shows, nothing more")
    check(asked(W.link(two.tiles[1].request, on: his)?.absoluteString, from) == [.step, .step], "\(word): the Virtual Desktop's link steps to it")
    // What his Mac's log held: a connection, the Desktop, no app. So it was this link that came, not Chrome's (rules.py has why).
    check(asked(whole, from) == [], "\(word): the widget's own link asks for no app")
}

// MARK: The button's word
for place in places { check(W.request(word: W.word((id(1), place))) == .init(macID: id(1), target: place.target), "the button: \(place.id)") }
check(W.word(nil) == "" && W.request(word: "") == nil, "no Mac: nothing asked for")
for bad in ["desktop", id(1), id(1) + "/", id(1) + "/x", "short/desktop", "/desktop", id(1).lowercased() + "O/desktop"] { check(W.request(word: bad) == nil, "no request: \(bad)") }

// MARK: Larger icons (SharpIcons)
let some = (0..<20).map { "com.x\($0)" }
var asks = SharpIcons.Asks()
check(asks.next(["a", "b", "a", "c", "d"]) { ["a": 64, "b": 160, "c": 159][$0] } == ["a", "c"], "asked for: the small ones that came, each once; one not come yet waits")
check(asks.next(["a"]) { _ in 64 } == ["a"] && asks.next(["a"]) { _ in 64 } == ["a"] && asks.next(["a"]) { _ in 64 } == nil, "three reports, then no more: an older Mac never answers")
check(asks.next(["a", "d"]) { _ in 64 } == ["d"], "another app still is")
check(asks.next(["b"]) { _ in 160 } == nil && asks.next([]) { _ in 64 } == nil, "none small: nothing in the report")
var fill = SharpIcons.Asks()
check(fill.next(some) { _ in 64 }?.count == 16, "sixteen at most")
check(SharpIcons.taken(["a", "b", "a", "", String(repeating: "x", count: 156)], sent: ["b"]) == ["a"], "sent: what is new, each once, and only what can be an app's ID")
check(SharpIcons.taken(some, sent: []).count == 16 && SharpIcons.taken(some, sent: Set(some.prefix(10))).count == 6 && SharpIcons.taken(some, sent: Set(some.prefix(16))).isEmpty, "sixteen to a connection")
check(SharpIcons.taken(nil, sent: []).isEmpty, "nobody asked")
check(SharpIcons.replaces(nil, with: 64) && SharpIcons.replaces(64, with: 160) && SharpIcons.replaces(64, with: 64) && !SharpIcons.replaces(160, with: 64), "a small one never takes a large one's place")
check(SharpIcons.pixels >= 150, "sharp at 50 points of three pixels")

let kinds = [W.Kind.mac, W.Kind.apps, W.Kind.places, W.Kind.macs, W.Kind.control]
check(kinds == ["me.saffer.sill.mac", "me.saffer.sill.apps", "me.saffer.sill.places", "me.saffer.sill.macs", "me.saffer.sill.open"], "the widgets' names to iOS, never renamed")

print("quick-widget: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
