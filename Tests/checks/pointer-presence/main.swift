import CoreGraphics
import Foundation

// H3 of docs/pointer-visibility-plan.md, the device's part: PointerPresence, PointerFeedState and
// PointerFeed, and PadCursor (iOSClient/PointerPresence.swift), compiled on their own:
//   swiftc -O iOSClient/PointerPresence.swift iOSClient/TrackpadMotion.swift Tests/checks/pointer-presence/main.swift -o check
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
typealias P = PointerPresence
typealias F = PointerFeedState

// MARK: What the sprite shows, row by row ("What the device draws")

func presence(_ control: P.Control, mac: CGPoint? = nil, inside: Bool = false, own: CGPoint? = nil, origin: P.Origin = .none,
              portrait: Bool, streaming: Bool = true) -> P {
    var p = P()
    p.control = control; p.mac = mac; p.macInside = inside
    p.setOwn(own, from: origin)
    p.portrait = portrait; p.streaming = streaming
    return p
}
let macAt = pt(0.40, 0.30), ownAt = pt(0.62, 0.55)
let layouts = [(false, "landscape"), (true, "portrait")]

// The Mac (or another device) moved it last: the Mac's pointer while it is over the stream, in every
// layout, whatever drew this device's own pointer before.
for (portrait, layout) in layouts {
    for origin in [P.Origin.trackpad, .pencil, .penHover, .none] {
        check(presence(.elsewhere, mac: macAt, inside: true, own: ownAt, origin: origin, portrait: portrait).sprite(now: 0) == macAt,
              "the Mac has it, over the stream: its pointer (\(layout), own from \(origin))")
        check(presence(.elsewhere, mac: macAt, inside: false, own: ownAt, origin: origin, portrait: portrait).sprite(now: 0) == nil,
              "the Mac has it, off the stream: hidden (\(layout), own from \(origin))")
    }
    check(presence(.elsewhere, mac: nil, inside: true, portrait: portrait).sprite(now: 0) == nil, "the Mac has it, no position yet: hidden (\(layout))")
}
// This device, with the on-screen trackpad: its own pointer in portrait only.
check(presence(.here, own: ownAt, origin: .trackpad, portrait: true).sprite(now: 0) == ownAt, "this device's trackpad, portrait: its own pointer")
check(presence(.here, own: ownAt, origin: .trackpad, portrait: false).sprite(now: 0) == nil, "this device's trackpad, landscape: hidden")
check(presence(.here, mac: macAt, inside: true, own: ownAt, origin: .trackpad, portrait: true).sprite(now: 0) == ownAt,
      "this device's trackpad in portrait: its own, never the Mac's last position")
check(presence(.here, mac: macAt, inside: true, own: ownAt, origin: .trackpad, portrait: false).sprite(now: 0) == nil,
      "this device's trackpad in landscape: not the Mac's last position either")
// This device, a finger on the stream, typing, a key, the iPad's own trackpad or mouse: hidden.
for (portrait, layout) in layouts {
    check(presence(.here, own: nil, origin: .none, portrait: portrait).sprite(now: 0) == nil, "this device, a finger or a key: hidden (\(layout))")
    check(presence(.here, mac: macAt, inside: true, own: ownAt, origin: .none, portrait: portrait).sprite(now: 0) == nil,
          "this device, no origin: hidden even with a position about (\(layout))")
}
// This device, with the Pencil: hidden (Q2), and shown in every layout with the flip.
for (portrait, layout) in layouts {
    var p = presence(.here, own: ownAt, origin: .pencil, portrait: portrait)
    check(p.sprite(now: 0) == nil, "the Pencil: hidden by default (\(layout))")
    p.pencilShowsPointer = true
    check(p.sprite(now: 0) == ownAt, "the Pencil with Q2's flip: shown (\(layout))")
}
check(P.pencilShowsPointerByDefault == false && P().pencilShowsPointer == false, "Q2's default: no Pencil arrow")
// This device, the Pencil hovering as a pen (kind 29): shown in every layout, Q2's flip or not, while
// the Mac's cursor is an app's own (kind 50), so a drawing app's brush outline is under it; hidden
// over a standard cursor, and when no kind 50 said (an older Mac); the tip landing makes it
// `.pencil` again, hidden.
check(P().cursorIsAppOwn == false, "no kind 50 yet: a standard cursor, as far as the Pencil goes")
for (portrait, layout) in layouts {
    for flip in [false, true] {
        var p = presence(.here, own: ownAt, origin: .penHover, portrait: portrait)
        p.pencilShowsPointer = flip
        check(p.sprite(now: 0) == nil, "a pen's hover over a standard cursor: hidden (\(layout), flip \(flip))")
        p.cursorIsAppOwn = true
        check(p.sprite(now: 0) == ownAt, "a pen's hover over an app's own cursor: shown (\(layout), flip \(flip))")
        p.setOwn(ownAt, from: .pencil)
        check(p.sprite(now: 0) == (flip ? ownAt : nil), "its tip landing: hidden again unless flipped (\(layout), flip \(flip))")
    }
    var moved = presence(.elsewhere, mac: macAt, inside: true, own: ownAt, origin: .penHover, portrait: portrait)
    check(moved.sprite(now: 0) == macAt, "a pen's hover, then the Mac moved it: the Mac's (\(layout))")
    moved.cursorIsAppOwn = true
    check(moved.sprite(now: 0) == macAt, "the Mac's over an app's own cursor too (\(layout))")
}
// Nothing streams: nothing shows, in any row.
for (portrait, layout) in layouts {
    for (control, origin) in [(P.Control.elsewhere, P.Origin.none), (.here, .trackpad), (.here, .pencil), (.here, .penHover), (.here, .none)] {
        var p = presence(control, mac: macAt, inside: true, own: ownAt, origin: origin, portrait: portrait, streaming: false)
        p.pencilShowsPointer = true
        check(p.sprite(now: 0) == nil, "nothing streams: hidden (\(control), \(origin), \(layout))")
    }
}
// A new session: the Mac has the pointer (Q6), and the arrow shows once it says where.
do {
    var p = P()
    check(p.control == .elsewhere && p.sprite(now: 0) == nil, "a new session: the Mac's, nothing to show yet")
    p.streaming = true
    check(p.sprite(now: 0) == nil, "streaming, no report yet: nothing")
    p.mac = macAt; p.macInside = true
    check(p.sprite(now: 0) == macAt, "the first report over the stream: the Mac's arrow")
}
// A rotation: the trackpad's arrow goes in landscape and comes back in portrait; the Mac's stays.
do {
    var p = presence(.here, own: ownAt, origin: .trackpad, portrait: true)
    p.portrait = false
    let landscape = p.sprite(now: 0)
    p.portrait = true
    check(landscape == nil && p.sprite(now: 0) == ownAt, "rotating with the trackpad's arrow: gone in landscape, back in portrait")
    var m = presence(.elsewhere, mac: macAt, inside: true, portrait: true)
    m.portrait = false
    check(m.sprite(now: 0) == macAt, "rotating with the Mac's arrow: it stays")
}

// MARK: The trackpad's linger (Q1)

do {
    var p = presence(.here, own: ownAt, origin: .trackpad, portrait: true)
    check(P.trackpadLingerByDefault == nil && p.trackpadLinger == nil, "Q1's default: no linger")
    p.fingers(1, now: 10)
    p.fingers(0, now: 10)
    check(p.sprite(now: 1_000) == ownAt && p.lingerEnds == nil, "without the linger the pad's arrow stays after the finger lifts")
    p.trackpadLinger = 2
    check(p.lingerEnds == 12, "with it, the timer is due at lift + 2 s: \(String(describing: p.lingerEnds))")
    check(p.sprite(now: 11.9) == ownAt && p.sprite(now: 12) == ownAt, "shown until 2 s after the lift")
    check(p.sprite(now: 12.001) == nil, "hidden after")
    p.fingers(1, now: 13)
    check(p.sprite(now: 20) == ownAt && p.lingerEnds == nil, "a finger down again: shown, no timer")
    p.fingers(2, now: 14)
    p.fingers(1, now: 15)
    check(p.lingerEnds == nil && p.sprite(now: 30) == ownAt, "one of two fingers lifting starts nothing")
    p.fingers(0, now: 16)
    check(p.lingerEnds == 18 && p.sprite(now: 18.5) == nil, "the last lifting starts it")
    var q = presence(.here, own: ownAt, origin: .trackpad, portrait: true)
    q.trackpadLinger = 2
    q.fingers(0, now: 5)
    check(q.lingerEnds == nil && q.sprite(now: 100) == ownAt, "no finger ever down: nothing lifted, nothing to hide")
    q.fingers(-3, now: 6)
    check(q.fingersOnTrackpad == 0 && q.lingerEnds == nil, "a negative count is none")
    // Only the pad's own arrow lingers.
    var r = p
    r.control = .elsewhere; r.mac = macAt; r.macInside = true
    check(r.lingerEnds == nil && r.sprite(now: 100) == macAt, "the Mac's arrow never lingers out")
    r = p; r.portrait = false
    check(r.lingerEnds == nil, "no timer in landscape (hidden anyway)")
    r = p; r.setOwn(ownAt, from: .pencil)
    check(r.lingerEnds == nil, "no timer for the Pencil")
    r = p; r.streaming = false
    check(r.lingerEnds == nil, "no timer while nothing streams")
}

// MARK: Following the feed

do {
    var feed = F()
    _ = feed.report(at: macAt, seen: 0, sentOnSession: 0, movePending: false, now: 1)
    var p = presence(.here, own: ownAt, origin: .trackpad, portrait: true)
    p.follow(feed)
    check(p.control == .elsewhere && p.mac == macAt && p.macInside && p.sprite(now: 1) == macAt, "the presence follows the feed: the Mac's")
    _ = feed.sent(.pointer(ownAt), now: 2)
    p.follow(feed)
    check(p.control == .here && p.sprite(now: 2) == ownAt, "…and back to this device's own")
}

// MARK: The portrait key row keeps what shows

do {
    // The Mac has the pointer, its arrow over the stream: a key row key makes it this device's own, where it is.
    let over = presence(.elsewhere, mac: macAt, inside: true, own: ownAt, origin: .trackpad, portrait: true)
    let kept = over.ownForKeyRow()
    check(kept?.own == macAt && kept?.origin == .trackpad, "the key row with the Mac's arrow showing: this device's own there")
    var after = over
    if let kept { after.setOwn(kept.own, from: kept.origin) }
    after.control = .here
    check(after.sprite(now: 0) == macAt, "…so the arrow stays where it was, not back at the pad's old cursor")
    // Off the stream: nothing to keep, and the pad's old cursor must not come back either.
    let off = presence(.elsewhere, mac: macAt, inside: false, own: ownAt, origin: .trackpad, portrait: true)
    let none = off.ownForKeyRow()
    check(none != nil && none?.own == nil && none?.origin == P.Origin.none, "the key row with the Mac's pointer off the stream: no own pointer")
    var hidden = off
    if let none { hidden.setOwn(none.own, from: none.origin) }
    hidden.control = .here
    check(hidden.sprite(now: 0) == nil, "…so nothing shows")
    let unknown = presence(.elsewhere, mac: nil, inside: true, own: ownAt, origin: .trackpad, portrait: true).ownForKeyRow()
    check(unknown != nil && unknown?.own == nil, "the Mac's, inside but no position: none either")
    // This device has it already: its own stays as it is (shown or not).
    for origin in [P.Origin.trackpad, .pencil, .penHover, .none] {
        check(presence(.here, own: ownAt, origin: origin, portrait: true).ownForKeyRow() == nil,
              "the key row while this device has the pointer (\(origin)): unchanged")
    }
}

// MARK: A new frame size re-centres this device's own pointer only while it shows

do {
    check(presence(.here, own: ownAt, origin: .trackpad, portrait: true).recentresOnNewFrame(now: 0), "the pad's arrow showing: re-centred")
    check(!presence(.here, own: ownAt, origin: .trackpad, portrait: false).recentresOnNewFrame(now: 0), "the pad's, in landscape (hidden): not")
    check(!presence(.elsewhere, mac: macAt, inside: true, own: ownAt, origin: .trackpad, portrait: true).recentresOnNewFrame(now: 0),
          "the Mac's arrow: not (its next report is in the new geometry)")
    check(!presence(.here, own: nil, origin: .none, portrait: true).recentresOnNewFrame(now: 0), "nothing of this device's: not")
    var pencil = presence(.here, own: ownAt, origin: .pencil, portrait: false)
    check(!pencil.recentresOnNewFrame(now: 0), "the Pencil's, hidden by default: not")
    pencil.pencilShowsPointer = true
    check(pencil.recentresOnNewFrame(now: 0), "…shown with Q2's flip: re-centred")
    var hovering = presence(.here, own: ownAt, origin: .penHover, portrait: true)
    hovering.cursorIsAppOwn = true
    check(hovering.sprite(now: 0) != nil && !hovering.recentresOnNewFrame(now: 0), "a hovering Pencil's, shown: not (its next hover says where it is)")
    check(!presence(.here, own: ownAt, origin: .trackpad, portrait: true, streaming: false).recentresOnNewFrame(now: 0),
          "nothing streams: not")
    var lingered = presence(.here, own: ownAt, origin: .trackpad, portrait: true)
    lingered.trackpadLinger = 2
    lingered.fingers(1, now: 0)
    lingered.fingers(0, now: 0)
    check(lingered.recentresOnNewFrame(now: 1) && !lingered.recentresOnNewFrame(now: 3), "Q1's flip: while it lingers, not after")
}

// MARK: Freshness (§3.3)

check(!P.isFresh(seen: 41, sentOnSession: 42, movePending: false), "seen 41 against 42 sent: stale")
check(P.isFresh(seen: 42, sentOnSession: 42, movePending: false), "seen 42 against 42: fresh")
check(!P.isFresh(seen: 42, sentOnSession: 42, movePending: true), "equal, with a move waiting to go out: stale")
check(P.isFresh(seen: 43, sentOnSession: 42, movePending: false), "more than sent: fresh")
check(P.isFresh(seen: nil, sentOnSession: 0, movePending: false), "nil against 0: fresh")
check(!P.isFresh(seen: nil, sentOnSession: 1, movePending: false), "nil against 1: stale")
check(P.isFresh(seen: 0, sentOnSession: 0, movePending: false) && !P.isFresh(seen: 0, sentOnSession: 0, movePending: true),
      "0 against 0: fresh, unless a move waits")
check(!P.isFresh(seen: -1, sentOnSession: 0, movePending: false), "a negative seen: stale")

// MARK: Restatements (§7.3)

let tiny = 0.001953125   // 2^-9, just under the tolerance, exact in binary
check(P.restatementTolerance == 0.002, "the tolerance is 0.002")
check(P.isRestatement(x: 0.25, y: 0.75, inside: true, anchor: pt(0.25, 0.75), recent: []), "at the anchor")
check(P.isRestatement(x: 0.25 + tiny, y: 0.75 - tiny, inside: true, anchor: pt(0.25, 0.75), recent: []), "within 0.002 of it on both axes")
check(!P.isRestatement(x: 0.2521, y: 0.75, inside: true, anchor: pt(0.25, 0.75), recent: []), "0.0021 off on x: not")
check(!P.isRestatement(x: 0.25, y: 0.7479, inside: true, anchor: pt(0.25, 0.75), recent: []), "0.0021 off on y: not")
check(!P.isRestatement(x: 0.25, y: 0.75, inside: false, anchor: pt(0.25, 0.75), recent: [pt(0.25, 0.75)]), "off the stream is never one")
check(P.isRestatement(x: 0.6, y: 0.1, inside: true, anchor: pt(0.25, 0.75), recent: [pt(0.1, 0.1), pt(0.6, 0.1 + tiny)]), "near a recent position")
check(!P.isRestatement(x: 0.6, y: 0.1, inside: true, anchor: nil, recent: []), "no anchor, nothing recent: not")
check(!P.isRestatement(x: 0.6, y: 0.1, inside: true, anchor: pt(0.25, 0.75), recent: [pt(0.5, 0.5)]), "far from all: not")

// MARK: The feed

do {
    var f = F()
    check(f.control == .elsewhere && f.mac == nil && !f.macInside && f.anchor == nil && f.reseeds == 0 && !f.carrying && f.recent.isEmpty,
          "a new feed: the Mac's, nothing known")
    check(f.sent(.pointer(pt(0.1, 0.2)), now: 1), "the first input brings the pointer here")
    check(f.control == .here && f.anchor == pt(0.1, 0.2) && f.recentPoints(now: 1) == [pt(0.1, 0.2)], "a pointer event: the anchor and the last 3 s")
    check(!f.sent(.pointer(pt(0.11, 0.2)), now: 1.01), "the next input: no change of hands")
    check(!f.sent(.other, now: 1.02) && f.anchor == pt(0.11, 0.2), "a key: here, the anchor unchanged")
    check(!f.sent(.scroll(pt(0.3, 0.3)), now: 1.03) && f.anchor == pt(0.11, 0.2) && f.recentPoints(now: 1.03).last == pt(0.3, 0.3),
          "a scroll: its location among the last 3 s, not the anchor")
    // The Mac's news takes it.
    check(f.report(at: pt(0.5, 0.5), seen: 4, sentOnSession: 4, movePending: false, now: 2) == .news(tookOver: true, changed: true),
          "a fresh report while here: news that takes the pointer")
    check(f.control == .elsewhere && f.mac == pt(0.5, 0.5) && f.macInside && f.anchor == pt(0.5, 0.5) && f.reseeds == 1,
          "…elsewhere, the Mac's position, the anchor there, one re-seed")
    check(f.report(at: pt(0.6, 0.5), seen: 4, sentOnSession: 4, movePending: false, now: 2.03) == .news(tookOver: false, changed: true)
          && f.reseeds == 2, "the Mac's pointer moving: news, no takeover, but a re-seed (the anchor moved)")
    check(f.report(at: pt(0.6, 0.5), seen: 4, sentOnSession: 4, movePending: false, now: 2.06) == .news(tookOver: false, changed: false)
          && f.reseeds == 2, "the same position again: nothing changed, no re-seed")
    check(f.report(at: nil, seen: 4, sentOnSession: 4, movePending: false, now: 2.09) == .news(tookOver: false, changed: true)
          && !f.macInside && f.mac == pt(0.6, 0.5) && f.anchor == pt(0.6, 0.5) && f.reseeds == 2,
          "off the stream: hidden; the last position and the anchor stay, no re-seed")
    // Stale reports change nothing.
    _ = f.sent(.pointer(pt(0.2, 0.2)), now: 3)
    let before = f
    check(f.report(at: pt(0.9, 0.9), seen: 4, sentOnSession: 5, movePending: false, now: 3.01) == .stale && f == before,
          "a report the Mac built before reading this device's input: stale, nothing changes")
    check(f.report(at: pt(0.9, 0.9), seen: 5, sentOnSession: 5, movePending: true, now: 3.02) == .stale && f == before,
          "a report while a move waits to go out: stale")
    check(f.report(at: pt(0.9, 0.9), seen: 5, sentOnSession: 5, movePending: false, now: 3.03) == .news(tookOver: true, changed: true)
          && f.reseeds == 3, "once the Mac has read it all: news, a takeover, a re-seed")
}
// The anchor: the newer of this device's last pointer event and the Mac's last position over the stream.
do {
    var f = F()
    _ = f.sent(.pointer(pt(0.1, 0.1)), now: 1)
    _ = f.report(at: pt(0.2, 0.2), seen: 1, sentOnSession: 1, movePending: false, now: 2)
    check(f.anchor == pt(0.2, 0.2), "the Mac's position after this device's: the Mac's")
    _ = f.sent(.pointer(pt(0.3, 0.3)), now: 3)
    check(f.anchor == pt(0.3, 0.3), "this device's after the Mac's: this device's")
    _ = f.sent(.scroll(pt(0.4, 0.4)), now: 4)
    _ = f.sent(.other, now: 5)
    check(f.anchor == pt(0.3, 0.3), "a scroll or a key leave it")
    _ = f.report(at: nil, seen: 4, sentOnSession: 4, movePending: false, now: 6)
    check(f.anchor == pt(0.3, 0.3), "a report off the stream leaves it")
    _ = f.report(at: pt(0.5, 0.5), seen: 3, sentOnSession: 4, movePending: false, now: 7)
    check(f.anchor == pt(0.3, 0.3), "a stale report leaves it")
}
// Re-seeds: news that takes the pointer from this device, or moves the anchor while the Mac has it
// (the review, 2026-09-27: a finger that landed while the Mac had the pointer carried on from where it
// landed after the Mac's mouse moved it on). This device's own input never re-seeds.
do {
    var f = F()
    _ = f.report(at: pt(0.2, 0.2), seen: 0, sentOnSession: 0, movePending: false, now: 1)
    check(f.reseeds == 1, "the session's first report moves the anchor: a re-seed")
    _ = f.report(at: pt(0.3, 0.2), seen: 0, sentOnSession: 0, movePending: false, now: 1.1)
    check(f.reseeds == 2 && f.anchor == pt(0.3, 0.2), "the Mac moving it on while it has it: a re-seed")
    _ = f.report(at: pt(0.3, 0.2), seen: 0, sentOnSession: 0, movePending: false, now: 1.15)
    _ = f.report(at: nil, seen: 0, sentOnSession: 0, movePending: false, now: 1.2)
    check(f.reseeds == 2, "the same place again, or off the stream while the Mac has it: none (the anchor stays)")
    _ = f.sent(.pointer(pt(0.4, 0.4)), now: 1.5)
    _ = f.sent(.scroll(pt(0.6, 0.6)), now: 1.6)
    _ = f.sent(.other, now: 1.7)
    check(f.reseeds == 2, "this device's own input: none")
    _ = f.report(at: nil, seen: 3, sentOnSession: 3, movePending: false, now: 2.1)
    check(f.reseeds == 3 && f.anchor == pt(0.4, 0.4), "a report off the stream that takes the pointer: a re-seed, the anchor where it was")
    _ = f.sent(.other, now: 3)
    _ = f.report(at: pt(0.5, 0.5), seen: 3, sentOnSession: 4, movePending: false, now: 3.1)
    check(f.reseeds == 3 && f.control == .here, "a stale report: none, and it takes nothing")
    _ = f.handedOver()
    _ = f.report(at: pt(0.4, 0.4), seen: 0, sentOnSession: 0, movePending: false, now: 3.2)
    check(f.reseeds == 3 && f.control == .here, "a restatement during a carry-over: none")
}
// A hand-over's carry-over.
do {
    var f = F()
    _ = f.sent(.pointer(pt(0.30, 0.40)), now: 10)
    _ = f.sent(.scroll(pt(0.70, 0.20)), now: 11)
    check(f.handedOver() && f.carrying, "a hand-over while this device has the pointer: it carries over")
    // The new connection's first reports: nothing read on it yet, so seen 0 against a count of 0.
    check(f.report(at: pt(0.30, 0.40), seen: 0, sentOnSession: 0, movePending: false, now: 12) == .restatement,
          "the Mac restating the anchor: this device's own doing")
    check(f.report(at: pt(0.30 + tiny, 0.40 - tiny), seen: 0, sentOnSession: 0, movePending: false, now: 12.03) == .restatement,
          "within 0.002 of it")
    check(f.report(at: pt(0.70, 0.20), seen: 0, sentOnSession: 0, movePending: false, now: 13.9) == .restatement,
          "a scroll's location from 2.9 s ago")
    check(f.control == .here && f.reseeds == 0 && f.mac == nil && f.carrying, "…none of them changed anything")
    check(f.report(at: pt(0.30, 0.40), seen: 0, sentOnSession: 1, movePending: false, now: 13.95) == .stale && f.carrying,
          "a stale one is stale first")
    var old = f
    check(old.report(at: pt(0.70, 0.20), seen: 0, sentOnSession: 0, movePending: false, now: 14.5) == .news(tookOver: true, changed: true),
          "that scroll's location 3.5 s later is news")
    var exact = f
    check(exact.report(at: pt(0.70, 0.20), seen: 0, sentOnSession: 0, movePending: false, now: 14) == .restatement,
          "…and exactly 3 s later still its own")
    var off = f
    check(off.report(at: nil, seen: 0, sentOnSession: 0, movePending: false, now: 12.1) == .news(tookOver: true, changed: true)
          && off.control == .elsewhere && !off.carrying, "off the stream during a carry-over: news, it takes the pointer")
    var far = f
    check(far.report(at: pt(0.9, 0.9), seen: 0, sentOnSession: 0, movePending: false, now: 12.2) == .news(tookOver: true, changed: true)
          && far.reseeds == 1 && !far.carrying, "a position of nobody's here: news, a takeover, the carry-over ends")
    check(far.report(at: pt(0.9 + tiny, 0.9), seen: 0, sentOnSession: 0, movePending: false, now: 12.23) == .news(tookOver: false, changed: true),
          "after news, a report near the new anchor is news too")
    // The first input on the new connection ends it.
    check(!f.sent(.pointer(pt(0.31, 0.40)), now: 15) && !f.carrying, "this device's first input on the new connection ends the carry-over")
    check(f.report(at: pt(0.31, 0.40), seen: 1, sentOnSession: 1, movePending: false, now: 15.5) == .news(tookOver: true, changed: true),
          "then even its own position reported back is news (the Mac read the input, so it is the Mac's doing)")
    // A hand-over while the Mac has the pointer carries nothing.
    var g = F()
    _ = g.report(at: pt(0.5, 0.5), seen: 0, sentOnSession: 0, movePending: false, now: 1)
    check(!g.handedOver() && !g.carrying, "a hand-over while the Mac has it: nothing to carry")
    check(g.report(at: pt(0.5, 0.5), seen: 0, sentOnSession: 0, movePending: false, now: 1.1) == .news(tookOver: false, changed: false),
          "…and its reports are news as ever")
    // A carry-over outlasts the Mac's reports, however many, until news or input.
    var h = F()
    _ = h.sent(.pointer(pt(0.5, 0.5)), now: 1)
    _ = h.handedOver()
    var restated = 0
    for i in 0..<100 where h.report(at: pt(0.5, 0.5), seen: 0, sentOnSession: 0, movePending: false, now: 1 + Double(i) * 0.03) == .restatement {
        restated += 1
    }
    check(restated == 100 && h.control == .here, "100 restatements over 3 s: this device keeps the pointer")
}
// The session ending.
do {
    var f = F()
    _ = f.sent(.pointer(pt(0.1, 0.1)), now: 1)
    _ = f.report(at: pt(0.2, 0.2), seen: 1, sentOnSession: 1, movePending: false, now: 2)
    _ = f.sent(.scroll(pt(0.3, 0.3)), now: 3)
    _ = f.handedOver()
    f.reset()
    check(f.control == .elsewhere && f.mac == nil && !f.macInside && f.anchor == nil && !f.carrying && f.recent.isEmpty,
          "tearDown: the Mac's, nothing known")
    check(f.reseeds == 1, "…but re-seeds only grow")
}
// The last 3 s, bounded.
do {
    var f = F()
    for i in 0..<5_000 { _ = f.sent(.pointer(pt(CGFloat(i) / 5_000, 0.5)), now: 100 + Double(i) * 0.0001) }
    check(f.recent.count == F.recentLimit, "5,000 moves in half a second keep the newest \(F.recentLimit): \(f.recent.count)")
    check(f.recent.last?.point == pt(4_999.0 / 5_000, 0.5) && f.recent.first?.point == pt(CGFloat(5_000 - F.recentLimit) / 5_000, 0.5),
          "…oldest dropped first")
    var g = F()
    _ = g.sent(.pointer(pt(0.1, 0.1)), now: 10)
    _ = g.sent(.pointer(pt(0.2, 0.2)), now: 12)
    _ = g.sent(.pointer(pt(0.3, 0.3)), now: 13.5)
    check(g.recent.count == 2 && g.recentPoints(now: 13.5) == [pt(0.2, 0.2), pt(0.3, 0.3)], "what is older than 3 s goes")
    check(g.recentPoints(now: 15) == [pt(0.2, 0.2), pt(0.3, 0.3)] && g.recentPoints(now: 15.0001) == [pt(0.3, 0.3)],
          "a position counts for 3 s exactly")
}
// The lock: sends and reports from two threads at once, each report judged against a count that only grows.
do {
    let feed = PointerFeed()
    let group = DispatchGroup()
    let counter = NSLock()
    var sentCount = 0
    DispatchQueue.global().async(group: group) {
        for i in 0..<20_000 {
            counter.lock(); sentCount += 1; counter.unlock()
            _ = feed.sent(i % 3 == 0 ? .other : .pointer(pt(0.5, 0.5)), now: Double(i) * 0.0001)
        }
    }
    var news = 0
    DispatchQueue.global().async(group: group) {
        for i in 0..<20_000 {
            counter.lock(); let n = sentCount; counter.unlock()
            if case .news = feed.report(at: pt(0.25, 0.25), seen: n, sentOnSession: n, movePending: false, now: Double(i) * 0.0001) { news += 1 }
        }
    }
    group.wait()
    let state = feed.current
    check(state.reseeds <= news && news > 0, "20,000 sends against 20,000 reports: \(news) news, \(state.reseeds) re-seeds")
    feed.reset()
    check(feed.current.control == .elsewhere && feed.current.anchor == nil && !feed.handedOver(), "the feed's reset and hand-over")
}

// MARK: The portrait pad's cursor

do {
    var pad = PadCursor()
    check(pad.cursor == pt(0.5, 0.5) && pad.reseedsSeen == 0, "the pad starts in the middle")
    pad.adopt(anchor: nil, reseeds: 3)
    check(pad.cursor == pt(0.5, 0.5) && pad.reseedsSeen == 3, "no anchor: the cursor stays; the count is seen")
    pad.adopt(anchor: pt(0.2, 0.9), reseeds: 3)
    check(pad.cursor == pt(0.2, 0.9), "a stroke's first finger carries on from the anchor")
    pad.adopt(anchor: pt(1.4, -0.2), reseeds: 3)
    check(pad.cursor == pt(1, 0), "an anchor out of range is clamped")
    pad.move(dx: -0.25, dy: 0.5)
    check(pad.cursor == pt(0.75, 0.5), "a move: travel added")
    pad.move(dx: 2, dy: -2)
    check(pad.cursor == pt(1, 0), "pushed past the edges: parked there")
    pad.catchUp(anchor: pt(0.1, 0.1), reseeds: 3)
    check(pad.cursor == pt(1, 0), "no re-seed since the pad last looked: it keeps its own cursor")
    pad.catchUp(anchor: pt(0.1, 0.1), reseeds: 4)
    check(pad.cursor == pt(0.1, 0.1) && pad.reseedsSeen == 4, "the Mac took over, or moved it on, mid-stroke: carry on from the anchor")
    pad.move(dx: 0.05, dy: 0)
    pad.catchUp(anchor: pt(0.1, 0.1), reseeds: 4)
    check(abs(pad.cursor.x - 0.15) < 1e-12 && pad.cursor.y == 0.1, "…once: the next move goes on from there")
    pad.catchUp(anchor: nil, reseeds: 5)
    check(abs(pad.cursor.x - 0.15) < 1e-12 && pad.reseedsSeen == 5, "a re-seed with no anchor leaves the cursor")
}

// MARK: The plan's rows as a session (the feed, the presence and the pad together)

do {
    var feed = F()
    var shown = P()
    shown.streaming = true
    shown.portrait = true
    var pad = PadCursor()
    var sent = 0
    func render() -> CGPoint? { shown.follow(feed); return shown.sprite(now: 0) }
    // Connect: the Mac reports its pointer; the arrow shows (Q6).
    _ = feed.report(at: pt(0.40, 0.30), seen: 0, sentOnSession: sent, movePending: false, now: 1)
    check(render() == pt(0.40, 0.30), "session: the Mac's arrow at connect")
    // A stroke on the pad starts where the Mac's arrow is, and the first move lands there plus the travel.
    pad.adopt(anchor: feed.anchor, reseeds: feed.reseeds)
    pad.catchUp(anchor: feed.anchor, reseeds: feed.reseeds)
    pad.move(dx: 0.01, dy: 0)
    shown.setOwn(pad.cursor, from: .trackpad)
    _ = feed.sent(.pointer(pad.cursor), now: 2); sent += 1
    check(render().map { abs($0.x - 0.41) < 1e-12 && $0.y == 0.30 } == true, "session: the pad carries on from the Mac's arrow")
    // A report the Mac built before reading that move: stale, the pad's arrow stays.
    check(feed.report(at: pt(0.40, 0.30), seen: 0, sentOnSession: sent, movePending: false, now: 2.01) == .stale && render() == pad.cursor,
          "session: the Mac's older report is dropped")
    // The finger rests; the Mac's mouse moves: the arrow jumps to it.
    _ = feed.report(at: pt(0.70, 0.60), seen: sent, sentOnSession: sent, movePending: false, now: 3)
    check(render() == pt(0.70, 0.60), "session: the Mac takes over, the arrow jumps")
    // The resting finger moves again: the pad re-seeds from the Mac's pointer, no jump back.
    pad.catchUp(anchor: feed.anchor, reseeds: feed.reseeds)
    pad.move(dx: 0.01, dy: 0.01)
    check(abs(pad.cursor.x - 0.71) < 1e-12 && abs(pad.cursor.y - 0.61) < 1e-12, "session: the pad goes on from the Mac's pointer")
    shown.setOwn(pad.cursor, from: .trackpad)
    _ = feed.sent(.pointer(pad.cursor), now: 4); sent += 1
    check(render() == pad.cursor, "session: the pad's arrow again")
    // Rotate to landscape: the pad's arrow goes; the Mac's mouse: its arrow shows there too.
    shown.portrait = false
    check(render() == nil, "session: landscape hides the pad's arrow")
    _ = feed.report(at: pt(0.2, 0.2), seen: sent, sentOnSession: sent, movePending: false, now: 5)
    check(render() == pt(0.2, 0.2), "session: the Mac's arrow in landscape")
    // A tap on the stream: this device's again, and hidden.
    shown.setOwn(nil, from: .none)
    _ = feed.sent(.pointer(pt(0.5, 0.5)), now: 6); sent += 1
    check(render() == nil, "session: a tap on the stream hides it")
    // The session moves to a new connection: the count restarts, the Mac restates the tap's position.
    sent = 0
    _ = feed.handedOver()
    _ = feed.report(at: pt(0.5, 0.5), seen: 0, sentOnSession: sent, movePending: false, now: 6.5)
    check(render() == nil && feed.control == .here, "session: after a move, no arrow for this device's own position")
    _ = feed.report(at: pt(0.8, 0.1), seen: 0, sentOnSession: sent, movePending: false, now: 7)
    check(render() == pt(0.8, 0.1), "session: the Mac's own move after it shows")
    // Nothing streams any more: hidden.
    shown.streaming = false
    check(render() == nil, "session: nothing streams, nothing shows")
}

// The review's case (2026-09-27), in the order TrackpadSurface calls it: a finger lands on the pad
// while the Mac has the pointer (touchesBegan's adopt), rests while the Mac's mouse moves it on, then
// moves (moveCursor's catchUp, then the travel), or taps (click's catchUp). Before the fix the pad
// went on from where the finger landed and pulled the Mac's pointer back across the frame.
do {
    var feed = F()
    var pad = PadCursor()
    _ = feed.report(at: pt(0.20, 0.20), seen: 0, sentOnSession: 0, movePending: false, now: 1)   // connect: the Mac's, at M1
    pad.adopt(anchor: feed.anchor, reseeds: feed.reseeds)                                        // the finger lands
    check(pad.cursor == pt(0.20, 0.20), "rest: the finger lands where the Mac's arrow is")
    _ = feed.report(at: pt(0.70, 0.70), seen: 0, sentOnSession: 0, movePending: false, now: 3)   // the Mac's mouse: M2
    pad.catchUp(anchor: feed.anchor, reseeds: feed.reseeds)
    pad.move(dx: 0.0184, dy: 0)
    check(abs(pad.cursor.x - 0.7184) < 1e-12 && pad.cursor.y == 0.70,
          "rest: the finger's first move after the Mac moved it on goes on from M2 (\(pad.cursor)), not from where it landed")
    // A tap after the same rest clicks where the pointer went, not where the finger landed.
    var feed2 = F()
    var tap = PadCursor()
    _ = feed2.report(at: pt(0.30, 0.60), seen: 0, sentOnSession: 0, movePending: false, now: 1)
    tap.adopt(anchor: feed2.anchor, reseeds: feed2.reseeds)
    _ = feed2.report(at: pt(0.55, 0.25), seen: 0, sentOnSession: 0, movePending: false, now: 2)
    tap.catchUp(anchor: feed2.anchor, reseeds: feed2.reseeds)
    check(tap.cursor == pt(0.55, 0.25), "rest: a tap clicks where the Mac's pointer went")
    // Another device drives while this one's finger rests: its reports re-seed the same way.
    var feed3 = F()
    var pad3 = PadCursor()
    _ = feed3.sent(.pointer(pt(0.5, 0.5)), now: 1)                                                // this device drove
    _ = feed3.report(at: pt(0.40, 0.40), seen: 1, sentOnSession: 1, movePending: false, now: 2)  // the other device took it
    pad3.adopt(anchor: feed3.anchor, reseeds: feed3.reseeds)                                     // the finger lands
    for i in 1...10 { _ = feed3.report(at: pt(0.40 + 0.01 * CGFloat(i), 0.40), seen: 1, sentOnSession: 1, movePending: false, now: 2 + 0.03 * Double(i)) }
    pad3.catchUp(anchor: feed3.anchor, reseeds: feed3.reseeds)
    check(pad3.cursor == pt(0.50, 0.40), "rest: another device driving on, the finger's move goes on from its latest position")
}

// MARK: TouchMode (issue #178: Direct Touch, or the whole picture as the Mac's trackpad)

check(TouchMode.defaultsKey == "Sill.touchMode", "TouchMode defaults key")
check(TouchMode.allCases == [.direct, .trackpad], "TouchMode cases")
check(TouchMode.direct.rawValue == "direct" && TouchMode.trackpad.rawValue == "trackpad", "what Sill.touchMode holds (`-Sill.touchMode trackpad`)")
check(TouchMode.direct.title == "Direct Touch" && TouchMode.trackpad.title == "Trackpad", "TouchMode titles")
check(TouchMode.stored(nil) == .direct && TouchMode.stored("unknown") == .direct && TouchMode.stored("") == .direct
      && TouchMode.stored("Trackpad") == .direct && TouchMode.stored("direct") == .direct && TouchMode.stored("trackpad") == .trackpad,
      "TouchMode.stored: Trackpad only for \"trackpad\"; nothing, or anything else, is Direct Touch")
check(TouchMode.showsPointer(isPortrait: true, mode: .direct) == true
      && TouchMode.showsPointer(isPortrait: false, mode: .direct) == false
      && TouchMode.showsPointer(isPortrait: false, mode: .trackpad) == true
      && TouchMode.showsPointer(isPortrait: true, mode: .trackpad) == true,
      "TouchMode.showsPointer: the trackpad's arrow in the laptop layouts, and in every layout in Trackpad mode")
// What the sprite then shows: the picture's trackpad's own pointer in every layout, as the on-screen one's in
// portrait (StreamScreen hands `showsPointer` to `PointerPresence.portrait`); Direct Touch sideways hides it.
for (portrait, mode, shows) in [(false, TouchMode.trackpad, true), (true, .trackpad, true), (true, .direct, true), (false, .direct, false)] {
    let p = presence(.here, own: ownAt, origin: .trackpad, portrait: TouchMode.showsPointer(isPortrait: portrait, mode: mode))
    check((p.sprite(now: 0) == ownAt) == shows, "the trackpad's pointer with \(mode) \(portrait ? "upright" : "sideways"): \(shows ? "shown" : "hidden")")
    // The Pencil and a finger elsewhere hide it, as in Direct Touch.
    check(presence(.here, own: ownAt, origin: .pencil, portrait: TouchMode.showsPointer(isPortrait: portrait, mode: mode)).sprite(now: 0) == nil,
          "the Pencil's pointer with \(mode): hidden (Q2)")
}

// Who takes what lands on the picture in Trackpad mode (the review's decision 4): a finger is the trackpad's;
// the Apple Pencil and a connected trackpad's or mouse's click, hover and scroll, and a trackpad's pinch or
// rotation, are the picture's own, as in Direct Touch.
check(TouchMode.Arrival.allCases == [.finger, .pencil, .pointerClick, .hover, .scroll, .transform], "every arrival")
check(TouchMode.taker(.finger) == .trackpad, "a finger: the trackpad's")
for arrival in [TouchMode.Arrival.pencil, .pointerClick, .hover, .scroll, .transform] {
    check(TouchMode.taker(arrival) == .picture, "\(arrival): the picture's, where it points")
}
check(TouchMode.Arrival.allCases.filter { TouchMode.taker($0) == .trackpad } == [.finger], "only a finger is the trackpad's")

// The Settings panel's words under Touch Mode (the review's, 2026-11-18), for an iPad and an iPhone.
let touchWords = "Direct Touch: tap what you want to click. Trackpad: the whole picture works as Mac mini’s trackpad. Drag to move the pointer, tap to click, tap with two fingers to right-click, touch and hold then drag to drag, and drag two fingers to scroll."
let noPinch = " In Trackpad mode, a pinch doesn’t zoom the picture."
let pencilAndTrackpad = " The Apple Pencil and a connected trackpad still click where they point."
check(TouchMode.footnote(mac: "Mac mini", device: "iPad") == touchWords + noPinch + pencilAndTrackpad, "the footnote on an iPad: \(TouchMode.footnote(mac: "Mac mini", device: "iPad"))")
check(TouchMode.footnote(mac: "Mac mini", device: "iPhone") == touchWords + noPinch, "the footnote on an iPhone: no Pencil, no connected trackpad")
check(TouchMode.footnote(mac: "the Mac", device: "iPhone").contains("works as the Mac’s trackpad."), "the panel's “the Mac” fallback")
check(TouchMode.footnote(mac: "Studio", device: "iPad").contains("as Studio’s trackpad") && !TouchMode.footnote(mac: "Studio", device: "iPad").contains("Mac mini"),
      "the Mac's own name")

// Where Touch Mode meets #404's Mac (2026-11-30): a Mac running the iPad app has no touch screen, and its mouse's and
// trackpad's clicks are iPadOS's pointer, which the pad over the picture hands on (`taker`), so Settings offers Touch
// Mode on an iPhone and an iPad alone.
check(TouchMode.offered(isiOSAppOnMac: false) && !TouchMode.offered(isiOSAppOnMac: true), "Touch Mode offered on an iPhone and an iPad, never on a Mac")
check(TouchMode.taker(.pointerClick) == .picture && TouchMode.taker(.scroll) == .picture,
      "on a Mac every click and scroll is the pointer's, which Trackpad mode would hand on to the picture anyway")

// Where Touch Mode meets Hold, Then Drag (TouchHold, #292) and Follow the Pointer (#327), settled 2026-11-30: both
// are Direct Touch's. In Trackpad mode a finger is the pad's (above), with a trackpad's own touch and hold, then
// drag, so the picture's hold never runs; and no pinch reaches the picture (a pinch is a finger's: the pad's), so
// the picture stays whole and the pointer has nothing to follow or slow down for. Settings dims both switches
// then, each keeping its value, its footnote saying why.
check(TouchMode.directTouchRowsAct(.direct) && !TouchMode.directTouchRowsAct(.trackpad),
      "Hold, Then Drag and Follow the Pointer act in Direct Touch alone")
check(TouchMode.allCases.allSatisfy { TouchMode.directTouchRowsAct($0) == (TouchMode.taker(.finger) == .picture || $0 == .direct) },
      "they act exactly where a finger on the picture is the picture's own")
check(TouchMode.directTouchRowsAct(TouchMode.stored(nil)) && TouchMode.directTouchRowsAct(TouchMode.stored("Trackpad"))
      && !TouchMode.directTouchRowsAct(TouchMode.stored("trackpad")),
      "a device that never chose, or holds a stray value, has them acting: Direct Touch")
check(TouchMode.holdThenDragInTrackpadMode == "In Trackpad mode, touch and hold, then drag, always drags, as on a trackpad.",
      "Hold, Then Drag's line in Trackpad mode: \(TouchMode.holdThenDragInTrackpadMode)")
check(TouchMode.followPointerInTrackpadMode == "In Trackpad mode, a pinch doesn’t zoom the picture, so it has nothing to follow.",
      "Follow the Pointer's line in Trackpad mode: \(TouchMode.followPointerInTrackpadMode)")
// The pinch's word is the same as in Touch Mode's own footnote, so the two never tell it two ways.
check(TouchMode.footnote(mac: "Mac mini", device: "iPhone").contains("In Trackpad mode, a pinch doesn’t zoom the picture")
      && TouchMode.followPointerInTrackpadMode.hasPrefix("In Trackpad mode, a pinch doesn’t zoom the picture"),
      "Follow the Pointer's line says the pinch as Touch Mode's footnote does")

// MARK: Trackpad Speed (issues #86 and #428; PR #172): how far the pointer moves for a stroke on the pad

// A slider in tenths from 0.5× to 1.8× with 1.0× in its middle since 2026-12-22 (Noah), five steps before.
let speeds = TrackpadSpeed.range.map { TrackpadSpeed(tenths: $0) }
check(TrackpadSpeed.defaultsKey == "Sill.trackpadSpeed", "Trackpad Speed's key")
check(TrackpadSpeed.range == 5...18 && speeds.count == 14 && TrackpadSpeed.standard.tenths == 10, "0.5× to 1.8× in tenths, 1.0× unless changed")
check(TrackpadSpeed(tenths: 4).tenths == 5 && TrackpadSpeed(tenths: 99).tenths == 18 && TrackpadSpeed(tenths: -3).tenths == 5, "kept in the range")

// Stored.
check(TrackpadSpeed.stored(nil) == .standard && TrackpadSpeed.stored("") == .standard && TrackpadSpeed.stored("turbo") == .standard
      && TrackpadSpeed.stored("Slow") == .standard && TrackpadSpeed.stored("nan") == .standard && TrackpadSpeed.stored("inf") == .standard,
      "a device that never chose, or holds a stray value, moves at 1.0×")
check(speeds.allSatisfy { TrackpadSpeed.stored($0.raw) == $0 }, "each speed read back as stored")
check(speeds.map(\.raw) == ["0.5", "0.6", "0.7", "0.8", "0.9", "1.0", "1.1", "1.2", "1.3", "1.4", "1.5", "1.6", "1.7", "1.8"], "what is stored")
check(TrackpadSpeed.stored("1.34").tenths == 13 && TrackpadSpeed.stored("1.35").tenths == 14 && TrackpadSpeed.stored("1").tenths == 10
      && TrackpadSpeed.stored("0.1").tenths == 5 && TrackpadSpeed.stored("1e300").tenths == 18 && TrackpadSpeed.stored("-2").tenths == 5,
      "a number off the grid to its nearest tenth, one outside the range to its end")
// The five steps' words, as the test builds before the slider stored them, each at its place.
let words: [(String, Int, CGFloat)] = [("slowest", 5, 0.625), ("slow", 8, 0.9375), ("normal", 10, 1.25), ("fast", 14, 1.75), ("fastest", 18, 2.25)]
for (word, tenths, was) in words {
    let now = TrackpadSpeed.stored(word)
    check(now.tenths == tenths, "a stored \(word) stands at \(now.label)")
    check(abs(now.travel - was) < (word == "slow" ? 0.07 : 1e-12), "\(word) moves as it did (Slow, ¾×, to the nearest tenth)")
}
check(TrackpadSpeed.steps.count == words.count, "no other word")
// What a test build with the five steps makes of a number: its rule for a word it does not know, Normal.
let before = ["slowest", "slow", "normal", "fast", "fastest"]
check(speeds.allSatisfy { !before.contains($0.raw) }, "a number is no step's word: that build moves at Normal")

// The slider.
check(speeds.first!.position == 0 && TrackpadSpeed.standard.position == 0.5 && speeds.last!.position == 1, "the ends at the ends, 1.0× in the middle")
check(zip(speeds, speeds.dropFirst()).allSatisfy { $0.position < $1.position }, "faster is further along")
check(speeds.allSatisfy { TrackpadSpeed(position: $0.position) == $0 }, "every speed at its place reads as itself")
check(abs(speeds[1].position - 0.1) < 1e-12 && abs(speeds[6].position - 0.5625) < 1e-12, "each half even: 0.6× a tenth along, 1.1× a sixteenth past the middle")
do {
    var last = 0, monotonic = true, detent = true, near = true
    for i in 0...10_000 {
        let p = Double(i) / 10_000, s = TrackpadSpeed(position: p)
        if s.tenths < last { monotonic = false }
        last = s.tenths
        if (0.4601...0.5399).contains(p) && s != .standard { detent = false }
        if !(0.4599...0.5401).contains(p), let best = speeds.map({ abs($0.position - p) }).min(), abs(s.position - p) > best + 1e-9 { near = false }
    }
    check(monotonic, "sliding on never goes back")
    check(detent, "1.0× for anything within 0.04 of the middle")
    check(near, "elsewhere the nearest tenth")
}
check(TrackpadSpeed(position: 0.545).tenths == 11 && TrackpadSpeed(position: 0.455).tenths == 10 && TrackpadSpeed(position: 0.445).tenths == 9, "just past it, the tenths beside")
check(TrackpadSpeed(position: -1).tenths == 5 && TrackpadSpeed(position: 7).tenths == 18 && TrackpadSpeed(position: .nan) == .standard, "a place off the slider")
check(TrackpadSpeed.standard.stepped(up: true).tenths == 11 && TrackpadSpeed.standard.stepped(up: false).tenths == 9
      && speeds.last!.stepped(up: true) == speeds.last! && speeds.first!.stepped(up: false) == speeds.first!, "VoiceOver's tenth, no further than the ends")
for a in speeds { for b in speeds {
    let expected = a.tenths != 10 && (b.tenths == 10 || (a.tenths < 10) != (b.tenths < 10))
    check(TrackpadSpeed.felt(from: a, to: b) == expected, "felt from \(a.label) to \(b.label): \(expected)")
} }
check(speeds.map(\.label).first == "0.5×" && TrackpadSpeed.standard.label == "1.0×" && TrackpadSpeed(tenths: 13).spoken == "1.3 times"
      && TrackpadSpeed.rowTitle == "Trackpad Speed" && TrackpadSpeed.reset == "Reset", "the row's words")

// 1.0× is the pad's constant before the setting, TrackpadSurface.travel = 1.25, bit for bit.
check(TrackpadSpeed.standard.travel == 1.25, "1.0×: 1.25 frames for a stroke across the pad, as before")
check(speeds.allSatisfy { abs($0.travel - 1.25 * CGFloat($0.tenths) / 10) < 1e-12 }, "each its multiple of it")

// The step: 1.0×'s is the formula TrackpadSurface.moveCursor had, bit for bit, over 5,000 random moves and pads.
do {
    var rng = SystemRandomNumberGenerator()
    var same = true, linear = true, even = true, scaled = true
    for _ in 0..<5_000 {
        let dx = CGFloat.random(in: -40...40, using: &rng), dy = CGFloat.random(in: -40...40, using: &rng)
        let w = CGFloat.random(in: 100...1400, using: &rng), h = CGFloat.random(in: 80...2400, using: &rng)
        let n = TrackpadSpeed.standard.step(dx: dx, dy: dy, width: w, ySpan: h)
        if n != CGPoint(x: dx / w * 1.25, y: dy / h * 1.25) { same = false }
        for s in speeds {
            let one = s.step(dx: dx, dy: dy, width: w, ySpan: h)
            let two = s.step(dx: 2 * dx, dy: 2 * dy, width: w, ySpan: h)
            // No acceleration: twice the finger's travel is twice the pointer's, whatever its speed.
            if abs(two.x - 2 * one.x) > 1e-9 || abs(two.y - 2 * one.y) > 1e-9 { linear = false }
            // Across and down alike: the speed scales both by its multiple.
            let k = CGFloat(s.tenths) / 10
            if abs(one.x - n.x * k) > 1e-9 || abs(one.y - n.y * k) > 1e-9 { scaled = false }
            if s != .standard, (dx != 0 && one.x == n.x) || (dy != 0 && one.y == n.y) { even = false }
        }
    }
    check(same, "1.0×'s step: the finger's travel ÷ the pad's width (and ÷ its span down) × 1.25, as before the setting")
    check(linear, "every speed linear: no acceleration, as before")
    check(scaled, "every speed scales a stroke across and down by its multiple")
    check(even, "every speed but 1.0× moves the pointer a different distance from it")
}
check(speeds.first!.step(dx: 100, dy: 0, width: 400, ySpan: 300) == CGPoint(x: 0.15625, y: 0)
      && speeds.last!.step(dx: 0, dy: -150, width: 400, ySpan: 300) == CGPoint(x: 0, y: -1.125),
      "a quarter stroke across at 0.5× is 0.156 of the frame; half a span up at 1.8× 1.125 of it (the edge stops it)")
// The span is the layout's: down a pad 300 pt wide, a portrait monitor's span (#538, PhonePortraitLayout.tallPictureSpan)
// stretches the stroke down, and Trackpad Speed scales that the same as across.
check(TrackpadSpeed(tenths: 8).step(dx: 300, dy: 300 * 3840 / 2160, width: 300, ySpan: 300 * 3840 / 2160) == CGPoint(x: 1, y: 1),
      "a picture taller than wide: a stroke of the pad's width across and of its span down move the pointer alike")
check(speeds.allSatisfy {
          $0.step(dx: 10, dy: 10, width: 0, ySpan: 300) == .zero && $0.step(dx: 10, dy: 10, width: 300, ySpan: 0) == .zero
              && $0.step(dx: 10, dy: 10, width: -1, ySpan: 300) == .zero
      }, "a pad with no size moves nothing")

// The words under the row.
let speedWords = "How far the pointer moves when you drag on the trackpad"
check(TrackpadSpeed.footnote(device: "iPhone", isiOSAppOnMac: false) == speedWords + ", and on the picture in Trackpad mode.",
      "the footnote on an iPhone: \(TrackpadSpeed.footnote(device: "iPhone", isiOSAppOnMac: false))")
check(TrackpadSpeed.footnote(device: "iPad", isiOSAppOnMac: false)
        == speedWords + ", and on the picture in Trackpad mode. A trackpad connected to this iPad moves at the iPad’s own speed.",
      "the footnote on an iPad: \(TrackpadSpeed.footnote(device: "iPad", isiOSAppOnMac: false))")
check(TrackpadSpeed.footnote(device: "iPad", isiOSAppOnMac: true) == speedWords + ".",
      "the footnote on a Mac (which says iPad): no Trackpad mode, no connected trackpad of an iPad")
check(TrackpadSpeed.footnote(device: "iPhone", isiOSAppOnMac: false).contains("in Trackpad mode") == TouchMode.offered(isiOSAppOnMac: false)
      && TrackpadSpeed.footnote(device: "iPad", isiOSAppOnMac: true).contains("Trackpad mode") == TouchMode.offered(isiOSAppOnMac: true),
      "the footnote names Trackpad mode exactly where Settings offers Touch Mode")

// MARK: How motion starts and accelerates (TrackpadMotion.swift)

for pictureless in [false, true] {
    check(TrackpadStrokeStart.after(pt(1, 1), pictureless: pictureless) == .waiting, "a small motion at touch-down moves nothing")
    check(TrackpadStrokeStart.after(pt(0, -2), pictureless: pictureless) == .waiting, "nor one at the dead zone's edge")
}
check(TrackpadStrokeStart.after(pt(-3, 4), pictureless: false) == .moves(pt(-3, 4)),
      "with a picture the pointer makes up the whole of the travel, as before Trackpad Only")
check(TrackpadStrokeStart.after(pt(9, 0), pictureless: true) == .anchors,
      "without one the first sample past the dead zone moves nothing, however far it is")
// Double-Tap Drag Speed: stored gap clamps to the slider range and falls back to 0.3 s.
check(TrackpadTapDrag.gap(nil) == 0.3 && TrackpadTapDrag.gap("0.5") == 0.3,
      "unset or non-number gaps use the 0.3 s default")
check(TrackpadTapDrag.gap(NSNumber(value: 0.05)) == 0.15 && TrackpadTapDrag.gap(NSNumber(value: 5)) == 0.9
      && TrackpadTapDrag.gap(NSNumber(value: Double.nan)) == 0.3,
      "out-of-range and non-finite gaps clamp or fall back")
check(TrackpadTapDrag.label(0.3) == "300 ms" && TrackpadTapDrag.label(0.15) == "150 ms",
      "the row shows the gap in milliseconds")
// Mac Tracking Speed: Apple's HIDAccelCurves parametric curve at tracking speed 1.0 (96 * f(v) Mac points/s
// for a finger speed of v inches/s), fed at 65% speed after hardware calibration; the three segments meet,
// direction is kept, Trackpad Speed scales it.
check(TrackpadMacTracking.curve(0) == 0 && abs(TrackpadMacTracking.curve(1) - (0.92 + 1.15 * 1.15 + 0.18 * 0.18 * 0.18)) < 1e-6,
      "the first segment is lin*x + (par*x)^2 + (cub*x)^3")
var lastCurve: CGFloat = 0, curveRises = true
for v in stride(from: CGFloat(0), through: 60, by: 0.25) {
    let f = TrackpadMacTracking.curve(v)
    if f < lastCurve - 1e-9 { curveRises = false }
    lastCurve = f
}
check(curveRises, "the curve rises monotonically across all three segments")
let at7 = TrackpadMacTracking.curve(7.0), below7 = TrackpadMacTracking.curve(6.999), above7 = TrackpadMacTracking.curve(7.001)
check(abs(at7 - below7) < 0.05 && abs(above7 - at7) < 0.05, "the polynomial meets its tangent at 7 in/s")
let at16 = TrackpadMacTracking.curve(16.0), above16 = TrackpadMacTracking.curve(16.001)
check(abs(above16 - at16) < 0.05, "the tangent meets the square-root segment at 16 in/s")
check(TrackpadMacTracking.pointerSpeed(1) == 96 * TrackpadMacTracking.curve(1), "Mac points/s is 96 times the curve")
do {
    var tracking = TrackpadMacTracking()
    var slow = CGPoint.zero
    for i in 0..<40 { slow = tracking.step(dx: 2, dy: 0, at: 1.000 + Double(i) * 0.016, displayWidth: 2560) }
    let slowSpeed = 2 / 0.016 / TrackpadMacTracking.pointsPerInch
    let slowExpected = TrackpadMacTracking.pointerSpeed(slowSpeed * TrackpadMacTracking.velocityScale) * 0.016
    check(slow.y == 0 && abs(slow.x * 2560 - slowExpected) < 1,
          "a slow steady move follows Apple's curve for its inches/s")
    tracking.reset()
    var fast = CGPoint.zero
    for i in 0..<30 { fast = tracking.step(dx: 16, dy: 0, at: 2.0 + Double(i) * 0.008, displayWidth: 2560) }
    let fastSpeed = 16 / 0.008 / TrackpadMacTracking.pointsPerInch
    let fastExpected = TrackpadMacTracking.pointerSpeed(fastSpeed * TrackpadMacTracking.velocityScale) * 0.008
    check(abs(fast.x * 2560 - fastExpected) < 1, "a fast move follows Apple's curve for its inches/s")
    check(fast.x / 16 > slow.x / 2 * 4, "a fast stroke moves much further per point than a slow one")
    var diagonal = TrackpadMacTracking()
    let d = diagonal.step(dx: -3, dy: 4, at: 1, displayWidth: 2560)
    check(abs(d.x / d.y + 3.0 / 4.0) < 1e-9 && d.x < 0 && d.y > 0, "acceleration keeps the stroke's direction")
    diagonal.reset()
    var scaled = TrackpadMacTracking()
    let plain = diagonal.step(dx: 5, dy: 0, at: 1, displayWidth: 2560)
    let faster = scaled.step(dx: 5, dy: 0, at: 1, displayWidth: 2560, scale: TrackpadSpeed(tenths: 14))
    check(abs(faster.x - 1.4 * plain.x) < 1e-12, "Trackpad Speed scales the Mac curve (1.4x is 1.4 times 1.0x)")
    var wide = TrackpadMacTracking()
    let onWide = wide.step(dx: 5, dy: 0, at: 1, displayWidth: 1470)
    var narrow = TrackpadMacTracking()
    let onNarrow = narrow.step(dx: 5, dy: 0, at: 1, displayWidth: 2560)
    check(abs(onWide.x * 1470 - onNarrow.x * 2560) < 1e-9, "the fraction is compensated by the Mac's display width")
}

// Time: the finger's real speed whatever the samples' spacing, and the easy start at a stroke's start alone.
do {
    typealias M = TrackpadMacTracking
    /// Mac points moved by a stroke of `speed` points a second, sampled at `times` after its anchor.
    func travel(_ speed: Double, _ times: [Double]) -> CGFloat {
        var m = M(), last = 5.0, sum: CGFloat = 0
        m.anchor(at: last)
        for t in times {
            sum += m.step(dx: CGFloat((5 + t - last) * speed), dy: 0, at: 5 + t, displayWidth: 1000).x * 1000
            last = 5 + t
        }
        return sum
    }
    func every(_ hz: Double, for seconds: Double) -> [Double] { (1...Int((seconds * hz).rounded())).map { Double($0) / hz } }
    for speed in [20.0, 300, 1500] {
        let at120 = travel(speed, every(120, for: 1)), at60 = travel(speed, every(60, for: 1))
        check(abs(at120 - at60) / at120 < 0.03, "\(speed) pt/s goes as far at 60 Hz as at 120: \(at60), \(at120)")
        let steady = M.pointerSpeed(CGFloat(speed) / M.pointsPerInch * M.velocityScale)
        check(abs(at120 - steady) / steady < 0.03, "\(speed) pt/s: the curve's speed: \(at120), \(steady)")
        // A main thread that held up a sample for 40 ms, or a slow finger whose samples are that far apart.
        let hitch = travel(speed, every(120, for: 0.5) + [0.54] + every(120, for: 0.46).map { 0.54 + $0 })
        check(abs(hitch - at120) / at120 < 0.03, "\(speed) pt/s loses nothing in a 40 ms gap: \(hitch), \(at120)")
        let sparse = travel(speed, every(20, for: 1))
        check(abs(sparse - at120) / at120 < 0.08, "\(speed) pt/s sampled every 50 ms is as fast: \(sparse), \(at120)")
    }
    // The start: 40% of the speed, over the anchor's real time.
    for interval in [1.0 / 120, 1.0 / 60] {
        var m = M()
        m.anchor(at: 5)
        let first = m.step(dx: CGFloat(300 * interval), dy: 0, at: 5 + interval, displayWidth: 1000).x * 1000
        let want = M.pointerSpeed(300 / M.pointsPerInch * M.startShare * M.velocityScale) * CGFloat(interval)
        check(abs(first - want) < 1e-9, "a stroke's first move is eased, timed from its anchor: \(first), \(want)")
        check(abs(m.step(dx: 0, dy: 0, at: 6, displayWidth: 1000).x) == 0, "no travel moves nothing")
    }
    // The feel, in numbers: Mac points for each of the finger's, once it is under way, and a first move's.
    for (speed, gain) in [(20.0, 0.461), (141, 0.789), (600, 2.046)] {
        let got = travel(speed, every(120, for: 2)) - travel(speed, every(120, for: 1))
        check(abs(got / CGFloat(speed) - gain) < 0.005, "\(speed) pt/s moves the pointer \(gain) times as far: \(got / CGFloat(speed))")
    }
    let eased = travel(300, [1.0 / 120]) * 120 / 300
    check(abs(eased - 0.293) < 0.005, "and a stroke's first move at 300 pt/s 0.29 times, not 1.22: \(eased)")
    // Half the way to a new speed in one sample at 120 Hz.
    var m = M()
    m.anchor(at: 5)
    for i in 1...60 { _ = m.step(dx: 1, dy: 0, at: 5 + Double(i) / 120, displayWidth: 1000) }
    let quick = m.step(dx: 3, dy: 0, at: 5 + 61.0 / 120, displayWidth: 1000).x * 1000
    let half = M.pointerSpeed(240 / M.pointsPerInch * M.velocityScale) / 120
    check(abs(quick - half) < 0.01, "the speed is smoothed as it was at 120 Hz: \(quick), \(half)")
    // Clocks and sizes that are none.
    var back = M()
    _ = back.step(dx: 5, dy: 0, at: 5, displayWidth: 1000)
    for time in [5.0, 4.0] {
        let p = back.step(dx: 5, dy: 0, at: time, displayWidth: 1000)
        check(p.x.isFinite && p.x > 0 && p.x < 0.1, "a clock that stands still or goes back flings nothing")
    }
    for width in [CGFloat.zero, -1, .nan] {
        check(back.step(dx: 5, dy: 0, at: 9, displayWidth: width) == .zero, "a display with no width moves nothing")
    }
    check(back.step(dx: .nan, dy: 0, at: 9, displayWidth: 1000) == .zero, "nor does travel that is no number")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
