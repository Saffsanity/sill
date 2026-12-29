import Foundation

// Quick launch: QuickOpen (the link, its pass, the shelf) and QuickOpenPolicy (to the Mac, on the Mac, what is remembered).
var passes = 0, fails = 0
func check(_ ok: Bool, _ name: String) { if ok { passes += 1 } else { fails += 1; print("FAIL \(name)") } }

typealias Q = QuickOpen
typealias P = QuickOpenPolicy
let mac = "ABCDEFGH01234567", other = "HGFEDCBA76543210", third = "ZZZZZZZZ00000000"
let pass = String(repeating: "0123456789abcdef", count: 4), wrong = String(repeating: "0123456789abcdee", count: 4)
let targets: [Q.Target] = [.desktop, .virtualDesktop, .lastWindow, .app("com.example.Notes-2_b")]

// MARK: The link
for t in targets {
    let r = Q.Request(macID: mac, target: t), url = Q.link(r, pass: pass)
    check(url != nil && Q.isLink(url!), "\(t): a link")
    check(url.flatMap { Q.request(from: $0, pass: pass) } == r, "\(t): read back as it was made")
    check(url.map { Q.request(from: $0, pass: nil) } == .some(nil), "\(t): nothing on a device without a pass")
    check(url.map { Q.request(from: $0, pass: wrong) } == .some(nil), "\(t): nothing with another device's pass")
    check(url.map { Q.request(from: $0, pass: "") } == .some(nil), "\(t): nothing against an empty pass")
}
check(Q.link(.init(macID: mac, target: .desktop), pass: pass)?.absoluteString == "sill://open?mac=\(mac)&show=desktop&pass=\(pass)", "the link as written")
func reads(_ text: String, _ p: String? = pass) -> Q.Request? { URL(string: text).flatMap { Q.request(from: $0, pass: p) } }
let good = "sill://open?mac=\(mac)&show=desktop&pass=\(pass)"
check(reads(good) != nil, "the plain link reads")
for (text, why) in [
    ("sill://open?mac=\(mac)&show=desktop", "no pass"),
    ("sill://open?mac=\(mac)&show=desktop&pass=", "an empty pass"),
    ("sill://open?mac=\(mac)&show=desktop&pass=\(pass.dropLast())", "a pass cut short"),
    ("sill://open?mac=\(mac)&show=desktop&pass=\(pass)0", "a pass made longer"),
    ("sill://open?mac=\(mac)&show=desktop&pass=\(wrong)", "another pass"),
    ("sill://open?mac=\(mac)&show=desktop&pass=\(wrong)&pass=\(pass)", "two passes"),
    ("sill://open?mac=\(mac)&mac=\(other)&show=desktop&pass=\(pass)", "two Macs"),
    ("sill://open?mac=\(mac)&show=desktop&show=virtual&pass=\(pass)", "two targets"),
    ("sill://open?show=desktop&pass=\(pass)", "no Mac"),
    ("sill://open?mac=\(mac)&pass=\(pass)", "no target"),
    ("sill://open?mac=\(mac.lowercased())&show=desktop&pass=\(pass)", "a Mac ID in lower case"),
    ("sill://open?mac=100.64.0.1&show=desktop&pass=\(pass)", "an address"),
    ("sill://open?mac=\(mac)&show=everything&pass=\(pass)", "an unknown target"),
    ("sill://open?mac=\(mac)&show=app&pass=\(pass)", "an app without its ID"),
    ("sill://open?mac=\(mac)&show=app&app=../../x&pass=\(pass)", "an app ID that is a path"),
    ("sill://open?mac=\(mac)&show=app&app=&pass=\(pass)", "an empty app ID"),
    ("sill://open?mac=\(mac)&show=desktop&app=com.a&pass=\(pass)", "an app beside the Desktop"),
    ("sill://open?mac=\(mac)&show=desktop&address=1.2.3.4&pass=\(pass)", "anything more"),
    ("sill://open?mac=\(mac)&show=desktop&pass=\(pass)#x", "a fragment"),
    ("sill://open/x?mac=\(mac)&show=desktop&pass=\(pass)", "a path"),
    ("sill://a@open?mac=\(mac)&show=desktop&pass=\(pass)", "a user"),
    ("sill://open:1?mac=\(mac)&show=desktop&pass=\(pass)", "a port"),
    ("https://open?mac=\(mac)&show=desktop&pass=\(pass)", "another scheme"),
    ("sill://pair?mac=\(mac)&show=desktop&pass=\(pass)", "another host"),
] { check(reads(text) == nil, "refused: \(why)") }
check(reads("sill://open?mac=\(mac)&show=desktop&pass=short", "short") == nil, "a pass too short to be one is none, even when both agree")
check(Q.isLink(URL(string: "SILL://Open?x")!) && !Q.isLink(URL(string: "sill://pair?x")!) && !Q.isLink(URL(string: "sill://")!), "which links are of this kind")
check(Q.link(.init(macID: "short", target: .desktop), pass: pass) == nil, "no link for what is no Mac ID")
check(Q.link(.init(macID: mac, target: .desktop), pass: "x") == nil, "no link without a pass")
check(Q.link(.init(macID: mac, target: .app("a b")), pass: pass) == nil, "no link for what is no app ID")
let p1 = Q.newPass(), p2 = Q.newPass()
check(Q.isPass(p1) && Q.isPass(p2) && p1 != p2, "a new pass is one, and another each time")
check(Q.same("ab", "ab") && !Q.same("ab", "ac") && !Q.same("ab", "bb") && !Q.same("ab", "abc") && !Q.same("abc", "ab"), "same")
check(Q.isAppID(String(repeating: "a", count: 155)) && !Q.isAppID(String(repeating: "a", count: 156)) && !Q.isAppID("é"), "an app ID's length and letters")

// MARK: The shelf
let notes = Q.App(id: "com.a.notes", name: "Notes"), web = Q.App(id: "com.a.web", name: "Web")
let ink = String(repeating: "0f", count: 16)
let full = Q.shelf(pass: pass, macs: [.init(id: mac, name: " Mac\nmini ", kind: "macmini", favorites: [notes, web, notes, .init(id: "no id", name: "x")], recent: [web]),
                                      .init(id: "bad", name: "x"), .init(id: mac, name: "again"),
                                      .init(id: other, name: "\n", kind: "Mac mini", favorites: [.init(id: "com.b", name: " ", icon: ink)],
                                            recent: [.init(id: "com.c", name: "C", icon: "../../shelf")])], last: other)
check(full?.macs.map(\.id) == [mac, other], "each Mac once, IDs only")
check(full?.macs.first?.name == "Mac mini" && full?.macs.last?.name == "Mac", "names on one line; none is Mac")
check(full?.macs.first?.favorites == [notes, web] && full?.macs.first?.recent == [web], "each app once in each list, IDs only")
check(full?.macs.last?.favorites == [.init(id: "com.b", name: "com.b", icon: ink)], "an app without a name shows its ID; its icon kept")
check(full?.macs.last?.recent == [.init(id: "com.c", name: "C")], "an icon that is not a name of ours is none")
check(full?.macs.map(\.kind) == ["macmini", nil], "a Mac's kind, only as MacKind spells one")
check(Q.isIcon(ink) && !Q.isIcon(ink + "0") && !Q.isIcon(String(ink.dropLast())) && !Q.isIcon(ink.uppercased()) && !Q.isIcon(""), "an icon's name")
check(Q.isKind("macmini") && Q.isKind("a1") && Q.isKind(String(repeating: "a", count: 24)) && !Q.isKind(String(repeating: "a", count: 25)) && !Q.isKind("") && !Q.isKind("Mac"), "a kind's word")
check(full?.last == other, "the last Mac kept")
check(Q.shelf(pass: pass, macs: [], last: mac)?.last == nil, "a last Mac that is not on it is none")
check(Q.shelf(pass: "x", macs: [], last: nil) == nil, "no shelf without a pass")
let many = Q.shelf(pass: pass, macs: (0..<20).map { .init(id: String(format: "%016d", $0), name: String(repeating: "n", count: 90),
                                                          favorites: (0..<12).map { .init(id: "a.\($0)", name: "A") }, recent: (0..<12).map { .init(id: "b.\($0)", name: "B") }) }, last: nil)
check(many?.macs.count == 16 && many?.macs.first?.favorites.count == 8 && many?.macs.first?.recent.count == 8 && many?.macs.first?.name.count == 64, "the caps")
check(Q.decode(full.flatMap(Q.encode)) == full && full != nil, "written and read back")
check(Q.decode(nil) == nil && Q.decode(Data("[]".utf8)) == nil, "nothing readable, no shelf")
check(Q.decode(Data("{\"pass\":\"\(pass)\",\"macs\":[{\"id\":\"bad\",\"name\":\"x\",\"favorites\":[],\"recent\":[]}]}".utf8))?.macs == [], "what is read is held to the same")
let words = full.flatMap(Q.encode).flatMap { String(data: $0, encoding: .utf8) } ?? ""
check(Set((try? JSONSerialization.jsonObject(with: Data(words.utf8)) as? [String: Any])?.keys.map { $0 } ?? []) == ["pass", "macs", "last"], "the shelf's keys, and no more")

// MARK: To the Mac
for usable in [true, false] { for pairing in [true, false] { for connected in [true, false] { for session in [nil, mac, other] as [String?] {
    let b = P.begin(usable: usable, pairing: pairing, connected: connected, session: session, macID: mac)
    let want: P.Begin = !usable || pairing ? .nothing : !connected ? .connect : session == mac ? .here : .leaveFirst
    check(b == want, "begin usable \(usable) pairing \(pairing) connected \(connected) session \(session ?? "-"): \(b)")
} } } }
check(P.row([(other, false, true), (mac, true, false), (nil, false, true), (mac, false, true)], macID: mac) == 3, "a listed row before the Remote one")
check(P.row([(other, false, true), (mac, true, false)], macID: mac) == 1, "the Remote row when it is the only one")
check(P.row([(other, false, true), (nil, false, true), (other, true, false)], macID: mac) == nil, "no row of another Mac's")
check(P.row([(mac, false, false)], macID: mac) == nil, "a row listed before its Mac's record: waited for, not dialled")
check(P.row([(mac, false, false), (mac, true, false)], macID: mac) == 1, "the Remote row beside one that cannot be dialled")

// MARK: On the Mac
func pend(_ t: Q.Target, _ change: (inout P.Pending) -> Void = { _ in }) -> P.Pending { var p = P.Pending(target: t, macID: mac, since: 100); change(&p); return p }
let ws: [P.Window] = [.init(id: 1, app: "a", title: "one", minimized: true), .init(id: 2, app: "a", title: "two"), .init(id: 3, app: "a", title: "three"),
                      .init(id: 4, app: "b", title: "two"), .init(id: 5, app: "c", title: "x", minimized: true)]
func last(_ app: String, _ title: String) -> P.Recent { .init(app: app, name: app.uppercased(), title: title) }
func act(_ t: Q.Target, _ s: P.Showing, last l: P.Recent? = nil, now: Double = 101) -> (P.Action, Bool) {
    let (a, n) = P.decide(pend(t), list: .init(showing: s, windows: ws), last: l, now: now); return (a, n == nil)
}
for t in targets {
    check(act(t, .nothing) == (.none, false), "\(t): waits while nothing streams")
    check(P.decide(pend(t), list: .init(showing: .desktop, windows: [], locked: true), last: nil, now: 101) == (.none, pend(t)), "\(t): waits while the Mac is locked")
    check(act(t, .desktop, now: 160.5) == (.none, true), "\(t): over after 60 s")
    check(act(t, .window(4), now: 99) == (.none, true), "\(t): over when the clock went back")
}
check(act(.lastWindow, .desktop, last: last("a", "two"), now: 160) == (.pick(2), true), "not over at 60 s")
check(act(.desktop, .desktop) == (.none, true) && act(.desktop, .window(2)) == (.desktop, true), "Desktop")
check(act(.lastWindow, .desktop, last: last("a", "three")) == (.pick(3), true), "last window: by app and title")
check(act(.lastWindow, .desktop, last: last("a", "gone")) == (.pick(2), true), "last window: its app's first that is open")
check(act(.lastWindow, .desktop, last: last("a", "one")) == (.pick(2), true), "last window: an open one before the one in the Dock")
check(act(.lastWindow, .desktop, last: last("c", "gone")) == (.pick(5), true), "last window: from the Dock when it has no other")
check(act(.lastWindow, .desktop, last: last("d", "two")) == (.none, true), "last window: an app without a window is the Desktop, never another app's window")
check(act(.lastWindow, .window(4), last: last("d", "two")) == (.desktop, true), "last window gone, another streams: the Desktop")
check(act(.lastWindow, .desktop) == (.none, true), "no last window: the Desktop")
check(act(.lastWindow, .window(3), last: last("a", "three")) == (.none, true), "last window: streams already")
check(act(.app("a"), .desktop) == (.pick(2), true), "an app: its first open window")
check(act(.app("a"), .desktop, last: last("a", "three")) == (.pick(3), true), "an app: the window watched last")
check(act(.app("a"), .desktop, last: last("b", "three")) == (.pick(2), true), "an app: another app's title says nothing")
check(act(.app("a"), .window(2)) == (.none, true), "an app: streams already")
check(act(.app("z"), .desktop) == (.open("z"), true) && act(.app("z"), .window(2)) == (.open("z"), true), "an app that is closed: opened")

// A session from before the tap, which may be gone though nothing has said so yet.
for t in targets {
    let h = P.here(t, macID: mac, since: 100)
    check(h.dialled && !h.answers, "\(t): on a session already there: no second dial, and no word of the Mac yet")
    check(P.decide(h, list: .init(showing: .window(4), windows: ws, stops: 3, stop: 1, virtual: 3), last: last("a", "two"), now: 101) == (.none, h), "\(t): asks nothing of a session that may be gone")
    check(P.heard(h, sent: 99.9) == h, "\(t): an answer to a ping from before the tap says nothing")
    check(P.heard(h, sent: 100).answers && P.heard(h, sent: 100.2).answers, "\(t): an answer to one after it does")
    check(P.decide(P.heard(h, sent: 100.2), list: .init(showing: .window(4), windows: ws), last: last("a", "two"), now: 101).action != .none, "\(t): then it asks")
    let gone = P.sessionEnded(h)
    check(gone.answers && gone.dialled && gone.target == t && gone.macID == mac && gone.since == 100, "\(t): the session was gone: the same request, for the reconnect's session")
    check(P.decide(gone, list: .init(showing: .nothing), last: nil, now: 102) == (.none, gone), "\(t): which waits for its Desktop as any")
    check(!P.sessionEnded(pend(t)).dialled, "\(t): one that waits for another Mac's session to end is still to dial")
}
check(P.decide(P.sessionEnded(P.here(.app("a"), macID: mac, since: 100)), list: .init(showing: .desktop, windows: ws), last: nil, now: 104) == (.pick(2), nil), "an app: brought on the reconnect's session")
check(P.decide(P.sessionEnded(P.here(.app("a"), macID: mac, since: 100)), list: .init(showing: .desktop, windows: ws), last: nil, now: 161) == (.none, nil), "over 60 s after the tap whatever the sessions")
check(P.sessionEnded(pend(.virtualDesktop) { $0.steps = 2; $0.expects = 3; $0.stepAt = 104; $0.cameBack = true; $0.dialled = true })
      == pend(.virtualDesktop) { $0.dialled = true }, "the steps start again with the next session")

check(P.inputEnds(streaming: true, locked: false) && !P.inputEnds(streaming: false, locked: false) && !P.inputEnds(streaming: true, locked: true)
      && !P.inputEnds(streaming: false, locked: true), "a click or a key ends it once something streams, never before, nor at the lock screen")

// The Virtual Desktop. A Mac of `stops` whose button steps as the real one does; lists come once a second.
func walk(stops: Int?, virtual: Int?, from: Int?, showing: P.Showing = .desktop, returns: Bool = false, lag: Int = 0, refuses: Bool = false,
          names: Int? = nil, seconds: Int = 40, drops: Int = 0, to target: Q.Target = .virtualDesktop, there: Bool = true, starts: Bool = false) -> (steps: Int, desktops: Int, stop: Int?, done: Bool, at: Int) {
    var p: P.Pending? = pend(target) { $0.there = there }, stop = from, shows = showing, back = returns, steps = 0, desktops = 0, queue: [(Int, () -> Void)] = []
    for s in 0..<seconds {
        for q in queue where q.0 <= s { q.1() }
        queue.removeAll { $0.0 <= s }
        guard let now = p else { return (steps, desktops, stop, true, s) }
        let shown = queue.isEmpty ? stop : (names ?? stop)
        let (a, n) = P.decide(now, list: .init(showing: shows, stops: stops, stop: shown, virtual: virtual, returns: back, startsOnVirtual: starts), last: nil, now: 100 + Double(s))
        p = n
        switch a {
        case .step, .stepAgain:
            check((a == .stepAgain) == (now.expects != nil && now.expects != 0 && stop != now.expects), "said as the same step again only when the last did not show")
            steps += 1
            if refuses || steps <= drops { break }
            queue.append((s + 1 + lag, { if back { back = false } else { stop = stop! % stops! + 1 } }))
        case .desktop: desktops += 1; queue.append((s + 1 + lag, { shows = .desktop }))
        case .none: break
        default: check(false, "\(target) asked for \(a)")
        }
    }
    return (steps, desktops, stop, p == nil, seconds)
}
check(walk(stops: 3, virtual: 3, from: 3) == (0, 0, 3, true, 1), "started on it: nothing stepped")
for from in 1...4 { for lag in [0, 2] {
    let w = walk(stops: 5, virtual: 4, from: from, lag: lag)
    check(w.steps == 4 - from && w.stop == 4 && w.done, "from stop \(from), lag \(lag): \(w)")
} }
check(walk(stops: 3, virtual: 1, from: 2).steps == 2, "round the end of the circle")
check(walk(stops: 2, virtual: 2, from: 1, lag: 3, names: 1).steps == 1, "one step while the list still names the old stop")
let odd = walk(stops: 3, virtual: 3, from: 2, lag: 4, names: 1)
check(odd.steps == 1 && odd.stop == 3, "a list that names another stop while the display is made: no second step: \(odd)")
let refused = walk(stops: 3, virtual: 3, from: 1, refuses: true)
check(refused.steps == 3 && refused.done && refused.at == 13 && refused.stop == 1, "a step the Mac refuses goes out twice more, then it is given up: \(refused)")
// Noah, 2026-12-27: "only works from Desktop 2". A Mac from before the name loses the step that comes as its picture changes.
for from in 1...3 { for drops in 0...2 {
    let w = walk(stops: 4, virtual: 4, from: from, drops: drops)
    check(w.stop == 4 && w.done && w.steps == 4 - from + drops, "from display \(from), \(drops) lost: \(w)")
} }
let slow = walk(stops: 3, virtual: 3, from: 2, lag: 2)
check(slow.steps == 1 && slow.stop == 3, "a display that takes 3 s to make is not stepped past: \(slow)")
check(P.waitsForStep(pend(.virtualDesktop) { $0.expects = 2 }) && !P.waitsForStep(pend(.virtualDesktop)) && !P.waitsForStep(pend(.virtualDesktop) { $0.expects = 2; $0.answers = false }),
      "looked at again while a step is owed, and only of a session that answers")

check(P.decide(pend(.virtualDesktop) { $0.steps = 1; $0.expects = 2; $0.again = 2; $0.stepAt = 100 }, list: .init(showing: .desktop, stops: 4, stop: 2, virtual: 4), last: nil, now: 101)
      == (.step, pend(.virtualDesktop) { $0.steps = 2; $0.expects = 3; $0.stepAt = 101 }), "each step has its own tries")
let asked = pend(.virtualDesktop) { $0.expects = 0; $0.stepAt = 100 }, held = P.List(showing: .window(4), windows: ws, stops: 3, stop: 1, virtual: 3)
check(P.decide(asked, list: held, last: nil, now: 105) == (.none, asked) && P.decide(asked, list: held, last: nil, now: 107) == (.none, nil), "a Desktop that does not come from a window is given up after 6 s")

// By its name, where the Mac takes it: one ask, from every state, and none where it shows.
for (showing, stop, returns) in [(P.Showing.desktop, 1, false), (.desktop, 2, false), (.desktop, 1, true), (.window(4), 1, false), (.window(4), 2, true), (.window(4), 3, false)] {
    check(P.decide(pend(.virtualDesktop), list: .init(showing: showing, windows: ws, stops: 3, stop: stop, virtual: 3, returns: returns, byName: true), last: nil, now: 101) == (.virtualDesktop, nil),
          "by name from \(showing), stop \(stop), returns \(returns)")
}
check(P.decide(pend(.virtualDesktop), list: .init(showing: .desktop, stops: 3, stop: nil, virtual: 3, byName: true), last: nil, now: 101) == (.virtualDesktop, nil), "and from a display that is no stop")
for returns in [false, true] {
    check(P.decide(pend(.virtualDesktop), list: .init(showing: .desktop, stops: 3, stop: 3, virtual: 3, returns: returns, byName: true), last: nil, now: 101) == (.none, nil), "it shows already: nothing asked")
}
check(P.decide(pend(.virtualDesktop), list: .init(showing: .desktop, stops: 2, stop: 1, virtual: nil, byName: true), last: nil, now: 101) == (.none, nil)
      && P.decide(pend(.virtualDesktop), list: .init(showing: .window(4), windows: ws, stops: 2, stop: 1, virtual: nil, byName: true), last: nil, now: 101) == (.desktop, nil), "a Mac without one: its Desktop")
check(P.decide(pend(.virtualDesktop), list: .init(showing: .nothing, stops: 3, stop: 1, virtual: 3, byName: true), last: nil, now: 101) == (.none, pend(.virtualDesktop)), "nothing yet: the start's hello asked for it")
check(P.decide(pend(.virtualDesktop), list: .init(showing: .desktop, stops: 3, stop: 1, virtual: 3, locked: true, byName: true), last: nil, now: 101) == (.none, pend(.virtualDesktop)), "nor of a locked Mac")
// The Desktop (2026-12-28: tapped while the Virtual Desktop showed, it changed nothing).
for there in [false, true] { for starts in [false, true] { for returns in [false, true] {
    check(P.decide(pend(.desktop) { $0.there = there }, list: .init(showing: .desktop, windows: ws, stops: 3, stop: 2, virtual: 3, returns: returns, byName: true, startsOnVirtual: starts), last: nil, now: 101) == (.none, nil),
          "a screen of the Mac's shows already: nothing asked")
} } }
for stops in 2...5 { for lag in [0, 2] { for there in [false, true] {
    let w = walk(stops: stops, virtual: stops, from: stops, lag: lag, to: .desktop, there: there)
    check(w.steps == 1 && w.desktops == 0 && w.stop == 1 && w.done, "from the Virtual Desktop, \(stops) stops, lag \(lag): one step, to the main display: \(w)")
} } }
for drops in 1...2 {
    let w = walk(stops: 3, virtual: 3, from: 3, drops: drops, to: .desktop)
    check(w.steps == 1 + drops && w.stop == 1 && w.done, "\(drops) lost: \(w)")
}
let kept = walk(stops: 3, virtual: 3, from: 3, refuses: true, to: .desktop)
check(kept.steps == 3 && kept.stop == 3 && kept.done, "a Mac that refuses is asked three times, then let be: \(kept)")
let homeAgain = walk(stops: 3, virtual: 3, from: 3, showing: .window(4), lag: 1, to: .desktop)
check(homeAgain.desktops == 1 && homeAgain.steps == 1 && homeAgain.stop == 1 && homeAgain.done, "from a window whose Desktop is the Virtual one: the Desktop, then the step: \(homeAgain)")
let screen = walk(stops: 3, virtual: 3, from: 2, showing: .window(4), to: .desktop)
check(screen.desktops == 1 && screen.steps == 0 && screen.stop == 2 && screen.done, "from a window whose Desktop is a screen: that screen, no step: \(screen)")
let fullHome = walk(stops: 3, virtual: 3, from: 3, returns: true, lag: 1, to: .desktop)
check(fullHome.steps == 2 && fullHome.stop == 1 && fullHome.done, "from an app's full screen on it: back first, then the step: \(fullHome)")
check(walk(stops: 3, virtual: 3, from: 3, to: .desktop, there: false, starts: true) == (0, 0, 3, true, 1), "a connection this tap made, with Start on the Virtual Desktop on: it stays there")
check(walk(stops: 3, virtual: 3, from: 3, to: .desktop, there: true, starts: true).stop == 1, "but a tap with the session there already leaves it, whatever that switch says")
check(P.here(.desktop, macID: mac, since: 100).there && P.sessionEnded(P.here(.desktop, macID: mac, since: 100)).there && !P.sessionEnded(pend(.desktop)).there && !pend(.desktop).there, "a session that was there at the tap is remembered, also past its end")
for (stops, virtual) in [(nil, nil), (1, 1), (3, nil), (3, 0), (3, 4)] as [(Int?, Int?)] {
    check(walk(stops: stops, virtual: virtual, from: 1, to: .desktop) == (0, 0, 1, true, 1), "no Virtual Desktop among the stops: nothing asked")
    let w = walk(stops: stops, virtual: virtual, from: 1, showing: .window(4), to: .desktop)
    check(w.desktops == 1 && w.steps == 0 && w.done, "and from a window the Desktop once")
}

// Sill for Mac itself is no app to open (2026-12-27: a tap on it in a widget crashed it).
let sillID = "me.saffer.sill.mac"
check(Q.isSill(sillID) && Q.isSill("Me.Saffer.Sill.Mac") && !Q.isSill("me.saffer.sill") && !Q.isSill("me.saffer.sill.mac.camera") && !Q.isSill("com.apple.Notes"), "which one is Sill")
check(Q.opening(.app(sillID)) == .desktop && Q.opening(.app("com.a")) == .app("com.a") && Q.opening(.lastWindow) == .lastWindow && Q.opening(.virtualDesktop) == .virtualDesktop, "asked for, the Desktop")
check(Q.request(from: URL(string: "sill://open?mac=\(mac)&show=app&app=\(sillID)&pass=\(pass)")!, pass: pass) == .init(macID: mac, target: .desktop), "a widget drawn before still holds it: its link opens the Desktop")
check(Q.link(.init(macID: mac, target: .app(sillID)), pass: pass) == Q.link(.init(macID: mac, target: .desktop), pass: pass), "and no new link names it")
for s in [P.Showing.desktop, .window(4)] { check(act(.app(sillID), s) == (s == .desktop ? .none : .desktop, true), "whoever asks: the Desktop, never Sill") }
let sills = Q.shelf(pass: pass, macs: [.init(id: mac, name: "M", favorites: [.init(id: sillID, name: "Sill"), .init(id: "com.a", name: "A")], recent: [.init(id: sillID, name: "Sill")])], last: nil)
check(sills?.macs[0].favorites.map(\.id) == ["com.a"] && sills?.macs[0].recent.isEmpty == true, "nor is it on the shelf, one written before included")
let withSill = P.Memory(recent: [last(sillID, "Settings")] + (0..<8).map { last("com.a\($0)", "") }, names: [sillID: "Sill", "com.a": "A"])
check(P.recent(withSill).count == 8 && !P.recent(withSill).contains { $0.id == sillID } && P.favorites([sillID, "com.a"], memory: withSill).map(\.id) == ["com.a"], "and it takes no other app's place")
check(P.watching(last(sillID, "Settings"), in: P.Memory()) == P.Memory(), "nor is it remembered")
let away = walk(stops: 3, virtual: 3, from: 2, showing: .window(4), lag: 1)
check(away.desktops == 1 && away.steps == 1 && away.stop == 3, "from a window: the Desktop once, then a step: \(away)")
let full2 = walk(stops: 3, virtual: 3, from: 2, returns: true, lag: 1)
check(full2.steps == 2 && full2.stop == 3, "from an app's full screen: back first, once: \(full2)")
check(walk(stops: 3, virtual: 3, from: 2, returns: true, refuses: true).steps == 1, "a way back the Mac refuses is tried once")
check(walk(stops: nil, virtual: nil, from: nil) == (0, 0, nil, true, 1), "a Mac with one stop: its Desktop")
check(walk(stops: 3, virtual: nil, from: 1).steps == 0 && walk(stops: 1, virtual: 1, from: 1).steps == 0 && walk(stops: 3, virtual: 4, from: 1).steps == 0
      && walk(stops: 3, virtual: 0, from: 1).steps == 0, "no Virtual Desktop among the stops: no step")
check(walk(stops: 3, virtual: nil, from: 1, showing: .window(4)).desktops == 1, "none, from a window: the Desktop")
let stuck = P.decide(pend(.virtualDesktop) { $0.steps = 3; $0.expects = 2; $0.stepAt = 100 }, list: .init(showing: .desktop, stops: 3, stop: 2, virtual: 3), last: nil, now: 101)
check(stuck == (.none, nil), "never more steps than stops")

// MARK: What is remembered
var m = P.Memory()
for (i, a) in ["a", "b", "c", "a"].enumerated() { m = P.watching(last(a, "t\(i)"), in: m) }
check(m.recent.map(\.app) == ["a", "c", "b"] && m.recent.first?.title == "t3", "the latest first, each app once, with its latest title")
check(P.watching(last("", "x"), in: m) == m && P.watching(last("no id", "x"), in: m) == m, "a window without an app's ID is not one")
let called = ["a": "Eh", "z": "Zed"]
check(P.brought(window: 3, app: nil, windows: ws, names: called) == .init(app: "a", name: "Eh", title: "three"), "brought to the Desktop: a thumbnail's window")
check(P.brought(window: nil, app: "a", windows: ws, names: called) == .init(app: "a", name: "Eh", title: "two"), "brought: an app's open window")
check(P.brought(window: nil, app: "z", windows: ws, names: called) == .init(app: "z", name: "Zed", title: ""), "brought: an app without a window, by its name alone")
check(P.brought(window: 99, app: nil, windows: ws, names: called) == nil && P.brought(window: nil, app: "y", windows: ws, names: called) == nil
      && P.brought(window: nil, app: nil, windows: ws, names: called) == nil, "brought: nothing the Mac does not list")
check(P.brought(window: 5, app: nil, windows: ws, names: [:])?.name == "c", "brought: an app without a name goes by its ID")
let opened = P.watching(P.brought(window: nil, app: "a", windows: [], names: called)!, in: .init())
check(P.decide(pend(.lastWindow), list: .init(showing: .desktop, windows: ws), last: opened.recent.first, now: 101) == (.pick(2), nil), "last window: of the app brought last, though the Desktop streamed")
let one = P.watching(last("a", "make"), in: .init()), moved = P.watching(last("a", "make: 41%"), in: .init())
check(one != moved && P.sameApps(one, moved), "a window's title alone changed: nothing to write down now")
check(!P.sameApps(one, P.watching(last("b", "make"), in: one)) && !P.sameApps(P.watching(last("b", "x"), in: one), P.watching(last("a", "x"), in: P.watching(last("b", "x"), in: one))),
      "another app, or the other one first: written")
var named = one; named.recent[0].name = "Eh"
check(!P.sameApps(one, named) && !P.sameApps(one, P.naming(["f"], from: [("f", "Eff")], in: one)), "an app's new name, a favorite's: written")
// MARK: Start on the Last Window (issue #510)
do {
    let onWindow = P.showing(.window(2), in: P.watching(last("a", "two"), in: P.Memory()))
    let onDesktop = P.showing(.desktop, in: onWindow)
    check(onWindow.onDesktop == false && onDesktop.onDesktop == true && onDesktop.recent == onWindow.recent, "whether the Desktop or a window was watched last, the windows kept")
    check(P.showing(.nothing, in: onWindow) == onWindow && P.showing(.nothing, in: onDesktop) == onDesktop, "nothing streaming (the session's end) changes neither")
    check(P.startsOnLast(on: true, nothingStreams: true, memory: onWindow), "on, a window watched last: a new connection goes to it")
    check(!P.startsOnLast(on: false, nothingStreams: true, memory: onWindow), "off: as before")
    check(!P.startsOnLast(on: true, nothingStreams: false, memory: onWindow), "something streams already, for another device: never taken away from it")
    check(!P.startsOnLast(on: true, nothingStreams: true, memory: onDesktop), "the Desktop watched last: the Desktop, not a window from before it")
    check(!P.startsOnLast(on: true, nothingStreams: true, memory: P.Memory()) && !P.startsOnLast(on: true, nothingStreams: true, memory: nil), "nothing watched yet: the Desktop")
    let old = try? JSONDecoder().decode(P.Memory.self, from: Data(#"{"recent":[{"app":"com.a","name":"A","title":"t"}],"names":{}}"#.utf8))
    check(old?.recent.count == 1 && P.startsOnLast(on: true, nothingStreams: true, memory: old), "a memory from before it reads, and its last window counts")
    let start = P.start(macID: mac, since: 100)
    check(start == pend(.lastWindow) { $0.dialled = true }, "the start is a quick launch for the last window, on the connection just made")
    check(P.decide(start, list: .init(showing: .nothing, windows: ws), last: last("a", "two"), now: 101) == (.none, start), "it waits for the Desktop to stream first")
    check(P.decide(start, list: .init(showing: .desktop, windows: ws), last: last("a", "two"), now: 101) == (.pick(2), nil), "then the window")
    check(P.decide(start, list: .init(showing: .desktop, windows: ws), last: last("d", "two"), now: 101) == (.none, nil), "the window gone: the Desktop stays")
    check(P.startKey == "Sill.startOnLastWindow" && P.startDefaultOn == false, "off unless turned on, under a key of its own")
}

var big = P.Memory(); for i in 0..<12 { big = P.watching(last("a\(i)", ""), in: big) }
check(big.recent.count == 8 && big.recent.first?.app == "a11", "eight at most, the oldest go")
m = P.naming(["f", "g"], from: [("f", "Eff"), ("g", "Gee"), ("h", "Aitch")], in: m)
check(m.names == ["f": "Eff", "g": "Gee"], "the favorites' names alone")
m = P.naming(["g", "f"], from: [("f", "Eff 2")], in: m)
check(m.names == ["f": "Eff 2", "g": "Gee"], "a favorite not listed now keeps its name")
check(P.naming(["f"], from: [], in: m).names == ["f": "Eff 2"], "one no longer a favorite goes")
check(P.favorites(["g", "x", "f"], memory: m) == [.init(id: "g", name: "Gee"), .init(id: "f", name: "Eff 2")], "favorites in their order; one without a name waits")
check(P.recent(m).map(\.id) == ["a", "c", "b"], "the latest first")
var wide = P.Memory(); for i in 0..<12 { wide.names["f\(i)"] = "F"; wide.recent.append(last("r\(i)", "")) }
check(P.favorites((0..<12).map { "f\($0)" }, memory: wide).count == 8 && P.recent(wide).count == 8, "eight of each on the shelf")
check(!P.recent(m).contains { $0.name.hasPrefix("t") }, "no title on the shelf")

// MARK: The icons, and when the widgets are told
let was = Q.shelf(pass: pass, macs: [.init(id: mac, name: "M", favorites: [.init(id: "a", name: "A")], recent: [.init(id: "a", name: "A", icon: ink), .init(id: "b", name: "B")]),
                                     .init(id: other, name: "O", favorites: [.init(id: "b", name: "B", icon: ink)])], last: nil)
check(P.icon(of: "a", on: mac, now: "new", before: was) == "new", "the icon the Mac shows now")
check(P.icon(of: "a", on: mac, now: nil, before: was) == ink, "else the one it had on the shelf, in either list")
check(P.icon(of: "b", on: mac, now: nil, before: was) == nil && P.icon(of: "a", on: "x", now: nil, before: was) == nil && P.icon(of: "a", on: mac, now: nil, before: nil) == nil,
      "never another Mac's")
let another = was.map { var s = $0; s.pass = String(repeating: "0", count: 64); return s }
check(was.flatMap(Q.face) == another.flatMap(Q.face) && was != another, "another pass changes nothing that is drawn")
check(!(was.flatMap(Q.face).flatMap { String(data: $0, encoding: .utf8) } ?? pass).contains(pass), "what the app keeps of it has no pass")
for change in [{ $0.macs[0].name = "N" }, { $0.macs[0].kind = "imac" }, { $0.macs[0].favorites.append(web) }, { $0.macs[0].recent.swapAt(0, 1) },
               { $0.macs[0].recent[0].icon = String(repeating: "1", count: 32) }, { $0.macs.removeLast() }, { $0.last = mac }] as [(inout Q.Shelf) -> Void] {
    var next = was!; change(&next)
    check(Q.face(next) != Q.face(was!), "what is drawn changed: told")
}

// MARK: What it says of itself (a widget only opened Sill on a real iPhone, and nothing could say why: 2026-12-27)
let doors: [P.Door] = [.link, .button, .menu], begins: [P.Begin] = [.nothing, .here, .connect, .leaveFirst]
let lines = doors.flatMap { d in targets.flatMap { t in begins.map { P.came(d, t, $0) } } }
check(Set(lines).count == 48, "each door, each thing asked for and each way there has a line of its own")
check(!lines.contains { $0.contains("Notes") || $0.contains(mac) }, "no app's name or ID and no Mac's in them")
check(P.came(.link, .app("a"), .here) == "Quick launch: a widget's link asks for an app; connected to that Mac already.", "a widget's app on the Mac that streams")
check(P.came(.button, .virtualDesktop, .connect) == "Quick launch: the Control Center button asks for the Virtual Desktop; connecting to that Mac.", "the button's Virtual Desktop")
let refusals: [P.Refused] = [.noGroup, .noShelf, .unreadable, .otherPass, .notOurs]
check((lines + refusals.map(P.letBe) + [P.End.asked, .already, .person, .late].map(P.ended)).allSatisfy { $0.utf8.count <= 200 && !$0.contains("\n") }, "each fits the Mac's log (DeviceNote.limit), on one line")
check(Set(refusals.map(P.letBe)).count == 5, "each reason a link was let be has its own")
let own = Q.link(.init(macID: mac, target: .desktop), pass: pass)!, zeros = String(repeating: "0", count: 64)
check(P.refused(own, pass: nil) == .noShelf && P.refused(own, pass: zeros) == .otherPass, "a link with no shelf here, and one of another pass")
check(P.refused(URL(string: own.absoluteString + "&more=1")!, pass: pass) == .notOurs && P.refused(URL(string: "sill://open?mac=\(mac)&show=desktop")!, pass: pass) == .otherPass, "one with something more in it, and one with no pass")
check(P.end(pend(.app("a")), .open("a"), now: 101) == .asked && P.end(pend(.app("a")), .pick(2), now: 101) == .asked, "an app or its window asked for")
check(P.end(pend(.desktop), .none, now: 101) == .already, "the Desktop while it shows: nothing asked, and said so")
check(P.end(pend(.desktop) { $0.steps = 1; $0.expects = 1 }, .none, now: 101) == .asked, "the Desktop reached from the Virtual one was asked for")
check(P.end(pend(.virtualDesktop) { $0.steps = 1 }, .none, now: 101) == .asked && P.end(pend(.virtualDesktop) { $0.expects = 2 }, .none, now: 101) == .asked
      && P.end(pend(.virtualDesktop) { $0.cameBack = true }, .none, now: 101) == .asked, "the Virtual Desktop reached by the button's steps was asked for")
check(P.end(pend(.app("a")), .none, now: 200) == .late, "over after its time")

print("quick-open: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
