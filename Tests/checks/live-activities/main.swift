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
func keeps(_ files: Bool, _ m: L.Microphone, _ card: Bool) -> Bool { L.keepsSession(filesCarried: files, microphone: m, goesOn: card) }
check("carried files keep the session, and nothing carried keeps none", keeps(true, .none, false) && !keeps(false, .none, false))
check("so does the microphone under its card, not without one, nor paused by a call (iOS lets nothing run for that)",
      keeps(false, .heard, true) && !keeps(false, .heard, false) && !keeps(false, .paused, true) && !keeps(false, .none, true))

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
check("nothing on its way has no words", L.words([], mac: "Mac") == nil)
check("never 100% before it is", words([L.Transfer(out: true, files: 1, moved: 999, total: 1000)]).detail.hasPrefix("99% "))
check("never past the end", words([L.Transfer(out: true, files: 1, moved: 12, total: 10)]) == L.Words(title: "Sending 1 file to MacBook Pro", detail: "100% · 10 bytes of 10 bytes", moved: 10, total: 10))
check("sizes as Finder counts", L.size(1, of: 999) == "1 byte of 999 bytes" && L.size(1_000, of: 12_340_000) == "1.0 KB of 12 MB" && L.size(9_960_000, of: 2_000_000_000_000) == "10 MB of 2.0 TB")

var next = words([sending])
check("told at once at first", L.tells(next, last: nil, at: 100, now: 100))
check("the same words are never told twice", !L.tells(next, last: next, at: 0, now: 100))
next.detail = "43%"
check("then once a second at most", !L.tells(next, last: words([sending]), at: 100, now: 100.9) && L.tells(next, last: words([sending]), at: 100, now: 101))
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
do {        // whatever happens in whatever order: at most one card, never one without a microphone, none begun away
    var b = L.Board(), rng = SystemRandomNumberGenerator(), good = true, standing = false, t = 0.0
    for _ in 0..<40_000 {
        t += Double.random(in: 0...900, using: &rng)
        let m: [L.Microphone] = [.none, .heard, .paused], places: [L.Place] = [.front, .leaving, .away]
        let n = now(m.randomElement()!, places.randomElement()!, t, wanted: Bool.random() || Bool.random() ? [.microphone, .files] : [.files], allowed: Int.random(in: 0..<9) > 0)
        switch b.look(n) {
        case .start: good = good && !standing && n.place != .away; standing = true
        case .change, .none: break
        case .end: good = good && standing; standing = false
        }
        if Int.random(in: 0..<20) == 0 { if b.swiped() { standing = false } }
        good = good && standing == (b.card != nil) && (b.card == nil || n.windows[0].microphone != .none && n.allowed && n.wanted.contains(.microphone))
            && (b.card.map { ($0.face.what == .paused) == (n.windows[0].microphone == .paused) } ?? true)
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
check("Stop only where there is something to stop", LiveFace.stop == "Stop Microphone" && face(.hears).stops(stale: false) && !face(.hears).stops(stale: true) && !face(.paused).stops(stale: false))
check("the clock, from its beginning to iOS's limit, while it is true", face(.hears).clock(stale: false) == t0...t0.addingTimeInterval(28_800) && face(.hears).clock(stale: true) == nil && face(.paused).clock(stale: false) == nil)
check("the signs", face(.hears).symbol(stale: false) == "mic.fill" && face(.paused).symbol(stale: false) == "mic.slash.fill" && face(.hears).symbol(stale: true) == "macbook")
for what in LiveFace.What.allCases {
    let f = face(what), back = (try? JSONEncoder().encode(f)).flatMap { try? JSONDecoder().decode(LiveFace.self, from: $0) }
    check("\(what): the extension reads what the app wrote, well under iOS's 4 KB", back == f && (try! JSONEncoder().encode(f)).count < 400)
}

// MARK: Words in Settings

func line(_ k: L.Kind) -> String { L.Copy.line(k, mac: "MacBook Pro", device: "iPhone") }

check("the names", L.Copy.title == "Live Activities" && L.Kind.allCases.map(L.Copy.name) == ["Files on Their Way", "Your Microphone"])
check("the files' sentence", line(.files) == "Files and photos you send or get go on to the end after you leave Sill, and you see how far they are.")
for kind in L.Kind.allCases {
    check("\(kind): a plain sentence or two", line(kind).hasSuffix(".") && line(kind).filter { $0 == "." }.count <= 2)
}
check("the microphone's says that Share Microphone stays the person's", line(.microphone)
      == "While an app on MacBook Pro listens, this iPhone’s microphone goes on after you leave Sill. Nothing is heard unless you turn on Share Microphone yourself.")
check("under it on an iPhone", L.Copy.footnote(on: true, device: "iPhone", kinds: L.Kind.allCases)
      == "See on your Lock Screen, and in the Dynamic Island if your iPhone has one, what goes on after you leave Sill. Each one uses battery only while it goes on.")
check("an iPad has no island", L.Copy.footnote(on: true, device: "iPad", kinds: L.Kind.allCases)
      == "See on your Lock Screen what goes on after you leave Sill. Each one uses battery only while it goes on.")
check("off: what happens then", L.Copy.footnote(on: false, device: "iPhone", kinds: L.Kind.allCases)
      == "Turned off, files stop about 30 seconds after you leave Sill, and your microphone stops at once.")
check("off, before iOS 26", L.Copy.footnote(on: false, device: "iPhone", kinds: [.microphone]) == "Turned off, your microphone stops as you leave Sill.")
check("iOS's own switch", L.Copy.blocked(device: "iPhone") == "Live Activities are off for Sill in iOS’s Settings, so your microphone stops when you leave Sill."
      && L.Copy.blocked(device: "iPad").contains("iPadOS’s") && L.Copy.openSettings == "Open Settings")
check("VoiceOver hears a tick as a switch", L.Copy.spoken(ticked: true) == "On" && L.Copy.spoken(ticked: false) == "Off")

print("live-activities: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
