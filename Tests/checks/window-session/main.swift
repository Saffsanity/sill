import Foundation

// WindowSessionPolicy (iOSClient/WindowSessionPolicy.swift), issue #359: what a Sill window's session does when the
// window goes out of sight, or for good, while Sill runs on. The rules alone; one window's life event by event; the
// reporter's evening as a model (every window closed, Sill for Mac opened again: how many come back), beside what 0.7.0
// did; then 20,000 random lives of a window, iOS suspending Sill as it does, against the invariants.

typealias W = WindowSessionPolicy

var fails = 0, passes = 0
func check(_ what: @autoclosure () -> String, _ ok: Bool, line: Int = #line) {
    if ok { passes += 1 } else { fails += 1; print("FAIL (line \(line)): \(what())") }
}
let grace = W.hiddenGrace
func session(_ connected: Bool = true, busy: Bool = false, pip: Bool = false, stays: Bool = false, files: Bool = false, microphone: Bool = false) -> W.Session {
    W.Session(connected: connected, busy: busy, pictureInPicture: pip, staysConnected: stays, transferring: files, microphone: microphone)
}

// MARK: The rules alone

check("a hidden window's session goes on for ten seconds", W.hiddenGrace == 10)
check("the grace is longer than iOS lets Sill run on by itself in the background (about 5 s), and than the Mac waits for a silent device after that",
      W.hiddenGrace >= 5 + 4)
for s in [session(pip: true), session(stays: true), session(files: true), session(microphone: true)] { check("kept: \(s)", W.keeps(s)) }
check("nothing else keeps a session: not that it is up, nor a dial", !W.keeps(session()) && !W.keeps(session(false, busy: true)))
for place in W.Place.allCases {
    for pip in [false, true] {
        let want = place == .shown || (place == .hidden && pip)
        check("a window \(place)\(pip ? " with Picture in Picture" : "") dials by itself: \(want)", W.dials(place, pictureInPicture: pip) == want)
    }
    check("a window \(place) may start the search nearby: \(place == .shown)", W.searchesNearby(place) == (place == .shown))
}
check("idle is neither a session nor anything else running", session(false).idle && !session().idle && !session(false, busy: true).idle)
check("what keeps a session is not a thing that runs", session(false, pip: true, stays: true, files: true).idle)

// The reconnect's 120 s count only while the window could try.
check("a loss before the window went keeps the time it had: 30 s of tries used, 30 s used still", W.lostAt(100, hiddenSince: 130, now: 1000) == 970)
check("a loss as the window went, or while it was out of sight, is a loss now", W.lostAt(130, hiddenSince: 130, now: 1000) == 1000 && W.lostAt(500, hiddenSince: 130, now: 1000) == 1000)
check("a window never out of sight changes nothing", W.lostAt(100, hiddenSince: nil, now: 1000) == 100)
check("nor does a clock that says it went after now", W.lostAt(100, hiddenSince: 1000, now: 900) == 100 && W.lostAt(100, hiddenSince: 900, now: 900) == 100)
check("the words: what the switch keeps, for a device with several windows", W.Copy.staysConnected == " With several Sill windows, one you can’t see stays connected while you use another.")

// MARK: One window, event by event

do {
    var life = W.Life()
    check("a window begins on screen, with nothing to look at", life.place == .shown && life.due == nil && life.hiddenSince == nil)
    check("on screen, a look asks nothing", life.look(session(), now: 5) == .none)
    var e = life.hid(session(), now: 100)
    check("out of sight, its session goes on and is looked at when the grace ends", life.place == .hidden && !e.end && !e.retire && !e.resume && e.lookAt == 100 + grace)
    check("a second word that it went changes nothing", life.hid(session(), now: 104) == .none && life.due == 100 + grace && life.hiddenSince == 100)
    e = life.look(session(), now: 104)
    check("looked at early (something changed), it goes on to the same end", !e.end && e.lookAt == 100 + grace)
    e = life.look(session(), now: 100 + grace)
    check("out of sight for the grace: its session ends, to come back with the window", e.end && !e.retire && !e.resume)
    e = life.look(session(false), now: 100 + 2 * grace)
    check("ended, it needs no other look", e == .none && life.due == nil)
    e = life.seen()
    check("seen again: what waited goes on, with the time it went", e.resume && e.hiddenSince == 100 && !e.end && life == W.Life())
    check("seen twice changes nothing", life.seen() == .none)
}
do {
    var life = W.Life()
    _ = life.hid(session(), now: 100)
    let e = life.seen()
    check("a glance at another window ends nothing", e.resume && !e.end && life.due == nil)
    let again = life.hid(session(), now: 109)
    check("and the next one has the whole grace again", again.lookAt == 109 + grace && !again.end)
}
// Kept, for as long as it lasts, and no longer.
for (what, kept) in [("Picture in Picture", session(pip: true)), ("Stay Connected in the Background", session(stays: true)), ("a transfer of files", session(files: true))] {
    var life = W.Life()
    var e = life.hid(kept, now: 100), now = 100.0
    for _ in 0..<50 {
        guard let at = e.lookAt else { check("\(what): looked at again", false); break }
        now = at
        e = life.look(kept, now: now)
        check("\(what) keeps a window's session out of sight, \(Int(now - 100)) s on", !e.end)
    }
    e = life.look(session(), now: now + 3)
    check("\(what) over: the grace begins there", !e.end && e.lookAt == now + 3 + grace)
    e = life.look(session(), now: now + 3 + grace)
    check("and the session ends with it", e.end)
}
do {
    // Something else of the window's runs: a tap's dial that comes up out of sight ends like any session.
    var life = W.Life()
    var e = life.hid(session(false, busy: true), now: 100)
    check("a dial under way is looked at", e.lookAt == 100 + grace)
    e = life.look(session(), now: 103)
    check("connected out of sight, it counts from when the window went", !e.end && e.lookAt == 100 + grace)
    e = life.look(session(), now: 100 + grace)
    check("and ends with the grace", e.end)
    var idle = W.Life()
    check("a window with nothing running is not looked at", idle.hid(session(false), now: 100) == .none && idle.due == nil && idle.place == .hidden)
    e = idle.look(session(), now: 200)
    check("a session that comes up there later has a grace of its own", !e.end && e.lookAt == 200 + grace)
    e = idle.look(session(), now: 200 + grace)
    check("and ends with it", e.end)
    _ = idle.look(session(false), now: 200 + 2 * grace)
    e = idle.look(session(), now: 300)
    check("so does the next", !e.end && e.lookAt == 300 + grace)
}
do {
    // iOS suspended Sill: the look comes late, and the window may be on its way back this very moment.
    var life = W.Life()
    _ = life.hid(session(), now: 100)
    var e = life.look(session(), now: 100 + grace + W.lateBy + 40)
    check("a look that comes late ends nothing", !e.end && e.lookAt == 100 + grace + W.lateBy + 40 + W.settle)
    e = life.look(session(), now: 100 + grace + W.lateBy + 40 + W.settle)
    check("still out of sight a second later, with Sill running: it ends", e.end)
    var just = W.Life()
    _ = just.hid(session(), now: 100)
    check("a look two seconds late is on time: a busy main thread, not a suspended Sill", just.look(session(), now: 100 + grace + 2).end)
}
do {
    var life = W.Life()
    _ = life.hid(session(), now: 100)
    var e = life.went()
    check("gone: everything ends, for good", e.retire && !e.end && !e.resume && e.lookAt == nil && life.place == .gone && life.due == nil)
    check("gone twice changes nothing", life.went() == .none)
    check("a window that is gone is not looked at", life.look(session(), now: 500) == .none && life.hid(session(), now: 500) == .none && life.place == .gone)
    e = life.seen()
    check("should its views turn up in a window after all, it lives again", e.resume && e.hiddenSince == nil && life == W.Life())
    var front = W.Life()
    check("a window closed while in front is gone too", front.went().retire && front.place == .gone)
}

// MARK: The reporter's evening (#359, 2026-11-20)

/// One client, as StreamClient+Window carries the rule out, or as 0.7.0 did: its session, its reconnect.
struct Client {
    let rule: Bool
    var life = W.Life()
    var connected = true
    var reconnects = false
    mutating func apply(_ e: W.Life.Effects) {
        if e.retire { connected = false; reconnects = false }
        if e.end, connected { connected = false; reconnects = true }
    }
    mutating func hide(_ now: Double) { if rule { apply(life.hid(session(connected), now: now)) } }
    mutating func look(_ now: Double) { if rule { apply(life.look(session(connected), now: now)) } }
    mutating func close() { if rule { apply(life.went()) } }
    /// Sill for Mac quit: the session is over, and the automatic reconnect waits for it.
    mutating func macQuits() { if connected { connected = false; reconnects = true } }
    /// Sill for Mac is there again: whoever dials by itself is back.
    mutating func macOpens() { if reconnects, !rule || W.dials(life.place, pictureInPicture: false) { connected = true; reconnects = false } }
}
func evening(rule: Bool) -> (devices: Int, back: Int) {
    var clients: [Client] = []
    var now = 0.0
    // "The network is too laggy, so I need to close the running one and reopen another one from time to time": five windows,
    // each closed before the next was opened, but the last.
    for i in 0..<5 {
        clients.append(Client(rule: rule))
        now += 600
        if i < 4 { clients[i].hide(now); clients[i].close() }
    }
    let devices = clients.filter(\.connected).count
    for i in clients.indices { clients[i].macQuits() }
    for i in clients.indices { clients[i].macOpens() }
    return (devices, clients.filter(\.connected).count)
}
check("0.7.0: five windows opened one after the other are five devices to the Mac, and five come back when it opens again: \(evening(rule: false))", evening(rule: false) == (5, 5))
check("now: the one that is open, before and after: \(evening(rule: true))", evening(rule: true) == (1, 1))
do {
    // Two windows, one behind the other for an hour: the Mac serves the one that is seen.
    var back = Client(rule: true)
    back.hide(0)
    back.look(grace)
    check("the window behind has no session once the grace is over", !back.connected && back.reconnects)
    back.macOpens()
    check("and does not come back while it is behind", !back.connected)
    _ = back.life.seen()
    back.macOpens()
    check("but does as it comes to the front", back.connected)
}

// MARK: Random lives

struct Random { var s: UInt64
    mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func chance(_ percent: Int) -> Bool { below(100) < percent }
}
var rng = Random(s: 0x359_0359_0359)
var ends = 0, lateLooks = 0, glances = 0, longest = 0.0
lives: for life in 0..<20_000 {
    var w = W.Life(), s = session(rng.chance(80), busy: rng.chance(30)), now = Double(rng.below(1000))
    var due: Double?, running = 0.0            // the next look, and how long the window has been out of sight, unkept, with Sill running
    var hidden = false, gone = false, since = 0.0
    func bad(_ why: String) { check("life \(life): \(why) at \(now)", false) }
    for _ in 0..<40 {
        let before = w
        var e = W.Life.Effects.none
        var suspended = false
        switch rng.below(9) {
        case 0, 1: e = w.hid(s, now: now); if !hidden, !gone { hidden = true; since = now; running = 0 }
        case 2: e = w.seen()
            if hidden && !e.resume { bad("a window seen again was not resumed") }
            if !hidden && !gone && e != .none { bad("a window on screen was resumed") }
            if hidden && e.hiddenSince != since { bad("the time it went was \(e.hiddenSince ?? -1), not \(since)") }
            if hidden, now - since < grace { glances += 1 }
            hidden = false; gone = false
        case 3 where rng.chance(20): e = w.went(); if !gone && !e.retire { bad("a window that went did not end its session") }; gone = true; hidden = false
        case 4: // What runs or keeps it changes, and the glue looks.
            s = session(rng.chance(70), busy: rng.chance(30), pip: rng.chance(15), stays: rng.chance(15), files: rng.chance(10))
            if W.keeps(s) || s.idle { running = 0 }
            e = w.look(s, now: now)
        case 5 where hidden: // iOS suspends Sill for a while; nothing runs, and the look comes late.
            now += 5 + Double(rng.below(600))
            suspended = true
            if let at = due, now >= at { e = w.look(s, now: now); if now > at + W.lateBy { lateLooks += 1; if e.end { bad("a look \(now - at) s late ended a session") } } }
        default: // Sill runs on to the next look, or for a while.
            let step = Double(1 + rng.below(6)), at = min(due ?? .infinity, now + step)
            if hidden, !W.keeps(s), !s.idle { running += at - now }
            now = at
            if let d = due, now >= d { e = w.look(s, now: now) }
        }
        if let at = e.lookAt { due = at } else if w.due == nil { due = nil }
        if w.place != (gone ? .gone : hidden ? .hidden : .shown) { bad("it is \(w.place)") }
        if e.end {
            ends += 1
            if !hidden { bad("a window that is not out of sight lost its session") }
            if W.keeps(s) { bad("a kept session ended") }
            if s.idle { bad("nothing to end") }
            if now - since < grace { bad("ended \(now - since) s after the window went") }
            longest = max(longest, running)
            s.connected = false; s.busy = false; running = 0
        }
        if gone && (e.end || e.resume || e.lookAt != nil) { bad("a window that is gone was asked for something") }
        if hidden, !s.idle, due == nil { bad("nothing will look at a session out of sight") }
        if hidden, let at = due, at > now + grace { bad("the next look is \(at - now) s away") }
        if !hidden, due != nil { bad("a look is due on a window that is not out of sight") }
        if e.resume, e.end || e.retire { bad("resumed and ended at once") }
        if before == w, e.retire { bad("retired twice") }
        // Never longer than the grace and the slack of a late look, while Sill runs: nobody's session is forgotten.
        if hidden, !W.keeps(s), !s.idle, !suspended, running > 2 * grace + W.lateBy { bad("a session out of sight for \(running) s of running") }
        if fails > 20 { break lives }
    }
}
check("the random lives saw what they are for: \(ends) ends, \(lateLooks) late looks, \(glances) glances", ends > 2_000 && lateLooks > 2_000 && glances > 2_000)
check("no session ran on unseen past the grace: \(longest) s at most", longest <= 2 * grace)

print(fails == 0 ? "ok: \(passes) checks" : "FAILED: \(fails) of \(passes + fails) checks")
exit(fails == 0 ? 0 : 1)
