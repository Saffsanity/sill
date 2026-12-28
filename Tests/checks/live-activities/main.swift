import Foundation

// LiveActivityPolicy.swift (iOSClient): Sill's Live Activities (docs/live-activities-plan.md).
typealias L = LiveActivities
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1 } else { fails += 1; print("FAIL", name) } }

// MARK: The switch and the ticks (Noah, 2026-12-26: "by default enable them all. Enable live activities by default.")

func choice(_ stored: [String: Any]) -> L.Choice { L.choice { stored[$0] } }
let fresh = choice([:])
check("on, with every kind ticked, until the person says otherwise", fresh == L.Choice() && fresh.on && L.Kind.allCases.allSatisfy(fresh.wants))
check("the keys, which keep a choice through every update", L.key == "Sill.liveActivities" && L.Kind.allCases.allSatisfy { L.tickKey($0) == "Sill.liveActivity.\($0.rawValue)" })
for kind in L.Kind.allCases {
    let one = choice([L.tickKey(kind): false])
    check("\(kind) unticked: that one alone goes", one.on && L.Kind.allCases.allSatisfy { one.wants($0) == ($0 != kind) })
    check("\(kind) ticked again", choice([L.tickKey(kind): true]) == fresh)
    let off = choice([L.key: false, L.tickKey(kind): false])
    check("the switch off: none, and the ticks are kept", L.Kind.allCases.allSatisfy { !off.wants($0) } && off.unticked == [kind])
}
check("a launch argument's words", !choice([L.key: "0"]).on && choice([L.key: "1"]).on && choice([L.tickKey(.files): "NO"]).unticked == [.files])

// MARK: Which kinds a device has

check("files need iOS 26, and are first", !L.kinds(system: 25, onMac: false).contains(.files) && L.kinds(system: 26, onMac: false) == L.Kind.allCases
      && L.kinds(system: 17, onMac: false) == L.Kind.allCases.filter { $0 != .files }
      && L.kinds(system: 27, onMac: false).first == .files)
check("none in the iPad app on a Mac", L.kinds(system: 27, onMac: true).isEmpty)

// MARK: Files on their way

let sending = L.Transfer(out: true, files: 3, moved: 1_218_000_000, total: 2_900_000_000)
let coming = L.Transfer(out: false, files: 1, moved: 0, total: 5_000_000, waits: nil, byPerson: false)
check("asked for: a transfer the person began, wanted, with Sill in front", L.asks(wanted: true, transfers: [sending], inBackground: false))
check("not unticked, not in the background (iOS starts none there), not with nothing on its way",
      !L.asks(wanted: false, transfers: [sending], inBackground: false) && !L.asks(wanted: true, transfers: [sending], inBackground: true)
      && !L.asks(wanted: true, transfers: [], inBackground: false))
check("files nobody here asked for do not begin one, but go along with one that does", !L.asks(wanted: true, transfers: [coming], inBackground: false)
      && L.asks(wanted: true, transfers: [coming, sending], inBackground: false))
check("at iOS's 30 seconds a transfer stops as before, unless its card carries it", L.stopsAtLimit(carried: false) && !L.stopsAtLimit(carried: true))
check("iOS ends its task with Sill in front: the transfer goes on; left or half covered, it was perhaps the person's stop", !L.stopsWithTask(.front) && L.stopsWithTask(.leaving) && L.stopsWithTask(.away))
func keeps(_ files: Bool, _ m: L.Microphone, _ card: Bool) -> Bool { L.keepsSession(filesCarried: files, microphone: m, goesOn: card) }
check("carried files keep the session, and nothing carried keeps none", keeps(true, .none, false) && !keeps(false, .none, false))
check("so does the microphone under its card, not without one, nor paused by a call (iOS lets nothing run for that)",
      keeps(false, .heard, true) && !keeps(false, .heard, false) && !keeps(false, .paused, true) && !keeps(false, .none, true))
for m in [L.Microphone.none, .heard, .paused] { for card in [false, true] {
    check("the Mac's sound goes on exactly as the microphone does (\(m), \(card ? "its card" : "no card"))", L.hearsMac(microphone: m, goesOn: card) == (m == .heard && card))
} }
check("and files alone bring no sound", keeps(true, .none, true) && !L.hearsMac(microphone: .none, goesOn: true))

func words(_ t: [L.Transfer], _ mac: String = "MacBook Pro") -> L.Words { L.words(t, mac: mac)! }
check("the mockup's words", words([sending]) == L.Words(title: "Sending 3 files to MacBook Pro", detail: "42% · 1.2 GB of 2.9 GB", moved: 1_218_000_000, total: 2_900_000_000))
check("one file from the Mac", words([coming]).title == "Receiving 1 file from MacBook Pro" && words([coming]).detail == "0% · 0 bytes of 5.0 MB")
let both = words([sending, L.Transfer(out: false, files: 2, moved: 50, total: 100_000_000)])
check("both ways at once: one card", both.title == "5 files on their way" && both.total == 3_000_000_000 && both.moved == 1_218_000_050 && both.detail.hasPrefix("40% · "))
let two = words([sending, sending])
check("two the same way are counted together", two.title == "Sending 6 files to MacBook Pro")
let waiting = L.Transfer(out: true, files: 3, moved: 0, total: 0, waits: "Waiting for MacBook Pro…")
check("before the first byte it says what it waits for, over an empty bar", words([waiting]).detail == "Waiting for MacBook Pro…" && words([waiting]).total == 1 && words([waiting]).moved == 0)
check("and once bytes go, how far", words([L.Transfer(out: true, files: 1, moved: 5, total: 10, waits: "Waiting…")]).detail == "50% · 5 bytes of 10 bytes")
check("a Mac with no name yet", words([sending], "").title == "Sending 3 files to your Mac")
func named(_ name: String?, _ files: Int = 1, out: Bool = true) -> L.Transfer { L.Transfer(out: out, files: files, name: name, moved: 1, total: 2) }
check("one file by its name, either way (Noah: \"File names can show on the lock screen\")", words([named("Budget.xlsx")]).title == "Sending Budget.xlsx to MacBook Pro"
      && words([named("Budget.xlsx", out: false)]).title == "Receiving Budget.xlsx from MacBook Pro")
check("several: the first name and how many more", words([named("Budget.xlsx", 3)]).title == "Sending Budget.xlsx and 2 more to MacBook Pro"
      && words([named("Budget.xlsx", 2, out: false)]).title == "Receiving Budget.xlsx and 1 more from MacBook Pro")
check("two transfers the same way: one name for all", words([named("a.pdf", 2), named("b.pdf", 3)]).title == "Sending a.pdf and 4 more to MacBook Pro")
check("both ways", words([named("a.pdf"), named("b.pdf", 2, out: false)]).title == "a.pdf and 2 more on their way")
check("no name yet: the count alone", words([named(nil)]).title == "Sending 1 file to MacBook Pro" && words([named("", 3)]).title == "Sending 3 files to MacBook Pro")
check("the first name there is", words([named(nil), named("b.pdf")]).title == "Sending b.pdf and 1 more to MacBook Pro")
check("a name that just fits is whole", L.short("Quarterly Budget 26.xlsx") == "Quarterly Budget 26.xlsx" && L.short("") == "")
check("a longer one is cut in its middle, its extension kept", L.short("Quarterly Budget 2026.xlsx") == "Quarterly Bu…t 2026.xlsx"
      && words([named("Quarterly Budget 2026.xlsx", 3)]).title == "Sending Quarterly Bu…t 2026.xlsx and 2 more to MacBook Pro")
for n in 0...300 {
    let name = String((0..<n).map { ["é", "ß", "漢", "👩‍👩‍👧", "a"][$0 % 5] }), cut = L.short(name)
    check("a name of \(n): never longer than fits, whole characters, its two ends its own", cut.count == min(n, L.nameFits) && (cut == name) == (n <= L.nameFits)
          && (cut == name || (cut.filter { $0 == "…" }.count == 1 && name.hasPrefix(cut.prefix { $0 != "…" }) && name.hasSuffix(cut.drop { $0 != "…" }.dropFirst()))))
}
check("nothing on its way has no words", L.words([], mac: "Mac") == nil)
check("never 100% before it is", words([L.Transfer(out: true, files: 1, moved: 999, total: 1000)]).detail.hasPrefix("99% "))
check("never past the end", words([L.Transfer(out: true, files: 1, moved: 12, total: 10)]) == L.Words(title: "Sending 1 file to MacBook Pro", detail: "100% · 10 bytes of 10 bytes", moved: 10, total: 10))
check("sizes as Finder counts", L.size(1, of: 999) == "1 byte of 999 bytes" && L.size(1_000, of: 12_340_000) == "1.0 KB of 12 MB" && L.size(9_960_000, of: 2_000_000_000_000) == "10 MB of 2.0 TB")

var next = words([sending])
check("told at once at first", L.tells(next, last: nil, at: 100, now: 100))
check("the same words are never told twice", !L.tells(next, last: next, at: 0, now: 100))
next.detail = "43%"
check("then once a second at most", !L.tells(next, last: words([sending]), at: 100, now: 100.9) && L.tells(next, last: words([sending]), at: 100, now: 101))
check("a name known at last is told at once", L.tells(words([named("a.pdf")]), last: words([named(nil)]), at: 100, now: 100.1))
check("but a new title at once", L.tells(both, last: next, at: 100, now: 100.1))

// MARK: Your microphone

for shared in [false, true] { for listens in [false, true] { for runs in [false, true] { for call in [false, true] {
    let want: L.Microphone = !shared || !listens ? .none : runs ? .heard : call ? .paused : .none
    check("shared \(shared), listens \(listens), runs \(runs), call \(call): \(want)", L.microphone(shared: shared, listens: listens, runs: runs, call: call) == want)
} } } }

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func now(_ m: L.Microphone, _ place: L.Place = .front, _ t: Double = 0, wanted: Set<L.Kind> = [.microphone], allowed: Bool = true, others: [L.Window] = []) -> L.Now {
    L.Now(windows: [L.Window(id: 1, mac: "MacBook Pro", kind: "macbookpro", microphone: m)] + others, wanted: wanted, allowed: allowed, place: place, device: "iPhone", at: t0.addingTimeInterval(t))
}
func face(_ what: LiveFace.What, since: Double = 0, _ mac: String = "MacBook Pro", _ kind: String? = "macbookpro") -> LiveFace {
    LiveFace(what: what, mac: mac, kind: kind, device: "iPhone", since: t0.addingTimeInterval(since))
}

do {        // a call on the Mac, start to end
    var b = L.Board()
    check("nothing to show, no card, no microphone away", b.look(now(.none)) == .none && b.card == nil && !b.goesOn(1))
    check("an app on the Mac listens: the card starts", b.look(now(.heard)) == .start(L.Card(window: 1, face: face(.hears))) && b.goesOn(1) && !b.goesOn(2))
    check("said once", b.look(now(.heard, .front, 5)) == .none)
    check("Sill leaves: it stands, its clock runs on", b.look(now(.heard, .leaving, 9)) == .none && b.look(now(.heard, .away, 10)) == .none && b.goesOn(1))
    check("a call on this device", b.look(now(.paused, .away, 60)) == .change(L.Card(window: 1, face: face(.paused))) && b.goesOn(1))
    check("and its end: the same clock", b.look(now(.heard, .away, 80)) == .change(L.Card(window: 1, face: face(.hears))))
    check("the call on the Mac ends: card and microphone go together", b.look(now(.none, .away, 100)) == .end && !b.goesOn(1) && b.card == nil)
    check("away, none starts again, so no microphone does", b.look(now(.heard, .away, 101)) == .none && !b.goesOn(1))
    check("back in front one does", b.look(now(.heard, .front, 120)) == .start(L.Card(window: 1, face: face(.hears, since: 120))))
}
do {
    var b = L.Board()
    check("unticked: none, so the microphone stops as Sill leaves", b.look(now(.heard, wanted: [.files])) == .none && !b.goesOn(1))
    check("nor with iOS's own switch off", b.look(now(.heard, allowed: false)) == .none && !b.goesOn(1))
    check("nothing starts for a microphone a call already has", b.look(now(.paused)) == .none)
    check("half covered, one may still start", b.look(now(.heard, .leaving)) != .none && b.goesOn(1))
    check("unticked while it stands: it goes", b.look(now(.heard, .away, 5, wanted: [.files])) == .end && !b.goesOn(1))
}
do {
    var b = L.Board()
    _ = b.look(now(.heard))
    check("iOS's switch turned off while it stands: it goes", b.look(now(.heard, .away, 5, allowed: false)) == .end && !b.goesOn(1))
}
do {
    var b = L.Board()
    _ = b.look(now(.heard))
    check("swiped away: Share Microphone goes off, and nothing goes on", b.swiped() && !b.goesOn(1) && b.card == nil)
    check("no second card in its place while the microphone still runs", b.look(now(.heard, .front, 1)) == .none && b.look(now(.heard, .leaving, 2)) == .none)
    check("turned on again, a new one", b.look(now(.none, .front, 3)) == .none && b.look(now(.heard, .front, 9)) == .start(L.Card(window: 1, face: face(.hears, since: 9))))
    check("a card that went before is nobody's to stop", { var e = L.Board(); return !e.swiped() }())
}
do {
    var b = L.Board()
    _ = b.look(now(.heard))
    b.refused()
    check("iOS refused it: not asked at every look", b.look(now(.heard, .front, 1)) == .none && !b.goesOn(1))
    check("asked again once Sill was away and is back", b.look(now(.none, .away, 2)) == .none && b.look(now(.heard, .front, 3)) != .none)
}
do {        // the app on the Mac listens all the while: only the return to Sill asks again
    var b = L.Board()
    _ = b.look(now(.heard))
    b.refused()
    check("asked again on the return, though the microphone never stopped being wanted", b.look(now(.heard, .away, 2)) == .none && b.look(now(.heard, .front, 3)) != .none)
}
do {
    var b = L.Board()
    _ = b.look(now(.heard))
    check("eight hours: iOS's limit, and the microphone's", b.look(now(.heard, .away, 8 * 3600 - 1)) == .none && b.look(now(.heard, .away, 8 * 3600)) == .end && !b.goesOn(1))
    check("not begun again out of sight", b.look(now(.heard, .away, 8 * 3600 + 60)) == .none)
}
do {
    var b = L.Board()
    _ = b.look(now(.heard))
    check("nor in front at once, while the same microphone runs on", b.look(now(.heard, .front, 8 * 3600)) == .end && b.look(now(.heard, .front, 8 * 3600 + 1)) == .none)
}
do {        // two Sill windows
    var b = L.Board()
    let other = L.Window(id: 2, mac: "Mac mini", kind: "macmini", microphone: .heard)
    _ = b.look(now(.heard))
    check("one card, about the window it began with", b.look(now(.heard, others: [other])) == .none && b.goesOn(1) && !b.goesOn(2))
    check("the microphone moves to the other window: the same card says so", b.look(now(.none, .front, 7, others: [other])) == .change(L.Card(window: 2, face: face(.hears, since: 7, "Mac mini", "macmini"))) && b.goesOn(2) && !b.goesOn(1))
    check("but not out of sight", b.look(now(.heard, .away, 8, others: [L.Window(id: 2, mac: "Mac mini")])) == .end)
}

// MARK: The way back

func left(_ place: L.Place, _ t: Double = 0, connected: Bool = true, waits: Bool = true, until: Double? = nil, _ m: L.Microphone = .none, wanted: Set<L.Kind> = Set(L.Kind.allCases),
          others: [L.Window] = [], used: Double? = 1) -> L.Now {
    L.Now(windows: [L.Window(id: 1, mac: "MacBook Pro", kind: "macbookpro", microphone: m, connected: connected, waits: waits, until: until.map(t0.addingTimeInterval), used: used)] + others,
          wanted: wanted, allowed: true, place: place, device: "iPhone", at: t0.addingTimeInterval(t))
}
func held(_ what: LiveFace.What = .held, since: Double = 0, until: Double? = nil) -> LiveFace {
    LiveFace(what: what, mac: "MacBook Pro", kind: "macbookpro", device: "iPhone", since: t0.addingTimeInterval(since), until: until.map(t0.addingTimeInterval))
}
do {        // a short trip away, and a long one
    var b = L.Board()
    check("in front there is no way back to show", b.look(left(.front)) == .none)
    check("Sill is left: the card starts, no microphone with it", b.look(left(.leaving)) == .start(L.Card(window: 1, face: held())) && !b.goesOn(1))
    check("iOS says how long", b.look(left(.away, 1, until: 30)) == .change(L.Card(window: 1, face: held(until: 30))))
    check("back in front: it goes", b.look(left(.front, 9)) == .end)
    _ = b.look(left(.leaving, 20)); _ = b.look(left(.away, 21, until: 50))
    check("the time is up: its last word", b.look(left(.away, 50, connected: false)) == .finish(L.Card(window: 1, face: held(.ended, since: 20))) && b.card == nil)
    check("said once", b.look(left(.away, 51, connected: false)) == .none)
    check("connected again on the way in, none starts", b.look(left(.leaving, 60)) == .none)
    check("the next time Sill is left, one does", b.look(left(.front, 61)) == .none && b.look(left(.leaving, 70)) == .start(L.Card(window: 1, face: held(since: 70))))
}
do {
    for (name, n) in [("unticked", left(.leaving, wanted: [.files, .microphone])), ("no session", left(.leaving, connected: false)),
                      ("nothing waits: a transfer, Picture in Picture, or Stay Connected off", left(.leaving, waits: false)), ("too late: Sill is away", left(.away))] {
        var b = L.Board()
        check("none: \(name)", b.look(n) == .none && b.card == nil)
    }
    var b = L.Board()
    _ = b.look(left(.leaving))
    check("something else keeps the session now: it goes, and says nothing of an end", b.look(left(.away, 1, waits: false)) == .end)
    b = L.Board(); _ = b.look(left(.leaving))
    check("swiped away, Share Microphone is left alone", !b.swiped())
    check("and it stays away until Sill is seen", b.look(left(.leaving, 1)) == .none && b.look(left(.front, 2)) == .none && b.look(left(.leaving, 3)) != .none)
    b = L.Board(); _ = b.look(left(.leaving)); b.refused()
    check("refused by iOS, not asked at every look", b.look(left(.leaving, 1)) == .none)
}
do {        // with the microphone
    var b = L.Board()
    check("the microphone comes first", b.look(left(.front, waits: false, .heard)) == .start(L.Card(window: 1, face: face(.hears))) && b.look(left(.leaving, 5, waits: false, .heard)) == .none)
    check("it ends with Sill away: the same card tells how long the session waits", b.look(left(.away, 60, until: 88)) == .change(L.Card(window: 1, face: held(since: 60, until: 88))) && !b.goesOn(1))
    b = L.Board(); _ = b.look(left(.front, waits: false, .heard))
    check("the session lost under it: it goes, with no last word", b.look(left(.away, 60, connected: false, waits: false)) == .end)
    b = L.Board(); _ = b.look(left(.leaving))
    check("an app on the Mac begins to listen as Sill is left: the microphone's takes its place", b.look(left(.leaving, 1, .heard)) == .change(L.Card(window: 1, face: face(.hears, since: 1))) && b.goesOn(1))
}
do {        // two windows
    let mini = L.Window(id: 2, mac: "Mac mini", kind: "macmini", connected: true, waits: true, used: 5)
    var b = L.Board()
    check("the session of the window used last", b.look(left(.leaving, others: [mini])) == .start(L.Card(window: 2, face: LiveFace(what: .held, mac: "Mac mini", kind: "macmini", device: "iPhone", since: t0))))
    check("and it stays with it", b.look(left(.away, 1, others: [mini], used: 9)) == .none)
}
check("how long, from what iOS says", L.until(remaining: 29.5, now: t0) == t0.addingTimeInterval(29.5) && L.until(remaining: .greatestFiniteMagnitude, now: t0) == nil && L.until(remaining: 0, now: t0) == nil)
check("old five seconds after its time, or as any card", L.stale(held(until: 30), now: t0) == t0.addingTimeInterval(35) && L.stale(held(), now: t0) == t0.addingTimeInterval(120))
check("the last word stays a quarter of an hour", L.lastWordFor == 900)

do {        // whatever happens in whatever order: at most one card, never one without a microphone, none begun away
    var b = L.Board(), rng = SystemRandomNumberGenerator(), good = true, standing = false, t = 0.0
    for _ in 0..<40_000 {
        t += Double.random(in: 0...900, using: &rng)
        let m: [L.Microphone] = [.none, .heard, .paused], places: [L.Place] = [.front, .leaving, .away]
        var n = left(places.randomElement()!, t, connected: Int.random(in: 0..<4) > 0, waits: Bool.random(), m.randomElement()!, wanted: Bool.random() || Bool.random() ? Set(L.Kind.allCases) : [.files])
        n.allowed = Int.random(in: 0..<9) > 0
        if !n.windows[0].connected { n.windows[0].microphone = .none }
        switch b.look(n) {
        case .start: good = good && !standing && n.place != .away; standing = true
        case .change, .none: break
        case .end, .finish: good = good && standing; standing = false
        }
        if Int.random(in: 0..<20) == 0 { _ = b.swiped(); standing = false }
        good = good && standing == (b.card != nil) && (b.card == nil || n.allowed && n.windows[0].connected && (b.card!.face.held
                ? n.place != .front && n.windows[0].waits && n.wanted.contains(.wayBack) : n.windows[0].microphone != .none && n.wanted.contains(.microphone)))
            && (b.card.map { $0.face.held || ($0.face.what == .paused) == (n.windows[0].microphone == .paused) } ?? true) && b.goesOn(1) == (b.card.map { !$0.face.held } ?? false)
    }
    check("40,000 random turns: one card at most, true at every one", good)
}
check("true for two minutes, said every minute", L.trueFor == 120 && L.saidEvery == 60)

// MARK: The card's words

func words(_ f: LiveFace, _ stale: Bool = false) -> [String] { let w = f.words(stale: stale); return [w.title, w.detail] }
check("heard", words(face(.hears)) == ["MacBook Pro hears you", "This iPhone’s microphone"])
check("a Mac with no name yet", words(face(.hears, "", nil))[0] == "Your Mac hears you")
check("paused", words(face(.paused)) == ["Microphone paused", "Paused during the call on this iPhone."])
check("Sill gone without a word: nothing is claimed", words(face(.hears), true) == ["Not up to date", "Tap to open Sill."] && words(face(.paused), true) == words(face(.hears), true))
check("the way back", words(held()) == ["Connected to MacBook Pro", "Tap to go back"] && words(held(.ended)) == ["Your session has ended", "Tap to go back to MacBook Pro"])
check("Sill gone without a word, its time is over all the same", words(held(until: 30), true) == words(held(.ended)))
check("its ring: only while it counts", held(until: 30).ring(stale: false) == t0...t0.addingTimeInterval(30) && held().ring(stale: false) == nil && held(until: 30).ring(stale: true) == nil
      && held(.ended, until: 30).ring(stale: false) == nil && held(since: 40, until: 30).ring(stale: false) == nil && face(.hears).ring(stale: false) == nil)
check("no Stop and no clock on it", !held().stops(stale: false) && held().clock(stale: false) == nil && held().symbol(stale: false) == "macbook.gen2")
check("Stop only where there is something to stop", LiveFace.stop == "Stop Microphone" && face(.hears).stops(stale: false) && !face(.hears).stops(stale: true) && !face(.paused).stops(stale: false))
check("the clock, from its beginning to iOS's limit, while it is true", face(.hears).clock(stale: false) == t0...t0.addingTimeInterval(28_800) && face(.hears).clock(stale: true) == nil && face(.paused).clock(stale: false) == nil)
check("the signs", face(.hears).symbol(stale: false) == "mic.fill" && face(.paused).symbol(stale: false) == "mic.slash.fill" && face(.hears).symbol(stale: true) == "macbook.gen2")
for what in LiveFace.What.allCases {
    let f = held(what, until: 30), back = (try? JSONEncoder().encode(f)).flatMap { try? JSONDecoder().decode(LiveFace.self, from: $0) }
    check("\(what): the extension reads what the app wrote, well under iOS's 4 KB", back == f && (try! JSONEncoder().encode(f)).count < 400)
}

// MARK: Words in Settings

func line(_ k: L.Kind) -> String { L.Copy.line(k, mac: "MacBook Pro", device: "iPhone", stays: true) }

check("the names", L.Copy.title == "Live Activities" && L.Kind.allCases.map(L.Copy.name) == ["Files on Their Way", "Your Microphone", "The Way Back"])
check("the way back's sentence, and what it needs", line(.wayBack) == "While your session waits, about 30 seconds, you see the time left. One tap brings you back."
      && L.Copy.line(.wayBack, mac: "Mac", device: "iPad", stays: false) == "Turn on Stay Connected in the Background to use this.")
check("the files' sentence", line(.files) == "Files and photos you send or get go on to the end after you leave Sill, and you see how far they are.")
for kind in L.Kind.allCases {
    check("\(kind): a plain sentence or two", line(kind).hasSuffix(".") && line(kind).filter { $0 == "." }.count <= 2)
}
check("the microphone's says that Share Microphone stays the person's", line(.microphone)
      == "While an app on MacBook Pro listens, this iPhone’s microphone and the sound from MacBook Pro go on after you leave Sill. Your microphone is only heard if you turn on Share Microphone.")
check("under it on an iPhone", L.Copy.footnote(on: true, device: "iPhone", kinds: L.Kind.allCases)
      == "See on your Lock Screen, and in the Dynamic Island if your iPhone has one, what goes on after you leave Sill. Each one uses battery only while it goes on.")
check("an iPad has no island", L.Copy.footnote(on: true, device: "iPad", kinds: L.Kind.allCases)
      == "See on your Lock Screen what goes on after you leave Sill. Each one uses battery only while it goes on.")
check("off: what happens then", L.Copy.footnote(on: false, device: "iPhone", kinds: L.Kind.allCases)
      == "Turned off, files stop about 30 seconds after you leave Sill, and your microphone stops at once.")
check("off, before iOS 26", L.Copy.footnote(on: false, device: "iPhone", kinds: [.microphone, .wayBack]) == "Turned off, your microphone stops as you leave Sill.")
check("iOS's own switch", L.Copy.blocked(device: "iPhone") == "Live Activities are off for Sill in iOS’s Settings, so your microphone stops when you leave Sill."
      && L.Copy.blocked(device: "iPad").contains("iPadOS’s") && L.Copy.openSettings == "Open Settings")
check("VoiceOver hears a tick as a switch", L.Copy.spoken(ticked: true) == "On" && L.Copy.spoken(ticked: false) == "Off")

print("live-activities: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
