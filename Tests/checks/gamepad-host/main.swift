import Foundation

// GamepadHostPolicy and PadReports (Sources/SillHost) against docs/game-controller-plan.md §7. Compiled with
// StreamProtocol's sources as one module (build.sh).
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

typealias Policy = GamepadHostPolicy
typealias Effect = GamepadHostPolicy.Effect
final class Connection {}
let c1 = Connection(), c2 = Connection(), c3 = Connection(), c4 = Connection()
let ipad = ObjectIdentifier(c1), phone = ObjectIdentifier(c2), third = ObjectIdentifier(c3), ipadAgain = ObjectIdentifier(c4)

func peer(_ name: String, key: String?, paired: Bool = true, takes: Bool = true) -> Policy.Peer {
    Policy.Peer(name: name, paired: paired, key: key, takes: takes)
}
func list(_ slots: [Int], names: [String]? = nil) -> PadList {
    PadList(pads: slots.enumerated().map { PadList.Pad(slot: $1, kind: "xbox", name: names?[$0] ?? "Xbox Wireless Controller") })
}
func states(_ pads: PadState...) -> PadStates { PadStates(seq: 1, pads: pads) }
func reports(_ e: [Effect]) -> [(Int, PadState)] { e.compactMap { if case .report(let n, let s) = $0 { return (n, s) } else { return nil } } }
func lines(_ e: [Effect]) -> [String] { e.compactMap { if case .line(let l) = $0 { return l } else { return nil } } }
func made(_ e: [Effect]) -> [Int] { e.compactMap { if case .make(let n) = $0 { return n } else { return nil } } }
func removed(_ e: [Effect]) -> [Int] { e.compactMap { if case .remove(let n) = $0 { return n } else { return nil } } }
func refusals(_ e: [Effect]) -> [PadStatus.State] { e.compactMap { if case .refused(let w) = $0 { return w } else { return nil } } }

/// A policy with the switch on, able, unlocked, and the iPad paired.
func ready() -> Policy {
    var p = Policy()
    _ = p.update(Policy.Mac(on: true, canMake: true, lock: .unlocked), now: 0)
    _ = p.update(peers: [ipad: peer("iPad", key: "K1")], now: 0)
    return p
}

// MARK: Taken or refused

do {
    var p = Policy()
    _ = p.update(peers: [ipad: peer("iPad", key: "K1")], now: 0)
    _ = p.update(Policy.Mac(on: false, canMake: true), now: 0)
    check(refusals(p.took(list([0]), from: ipad, now: 0)) == [.off], "the switch off: refused off")
    check(p.status(ipad) == PadStatus(state: .off), "the device hears off")
    _ = p.update(Policy.Mac(on: false, canMake: false), now: 0)
    check(p.status(ipad)?.why == .notReady, "a build that can't, the switch off too: notReady, never sent to turn on a switch that would do nothing")
    _ = p.update(Policy.Mac(on: true, canMake: false), now: 0)
    check(refusals(p.took(states(PadState(slot: 0)), from: ipad, now: 0)) == [.notReady], "a build that can't: notReady")
    check(p.status(ipad)?.why == .notReady, "the device hears notReady")
    _ = p.update(Policy.Mac(on: true, canMake: true, lock: .screenLocked), now: 0)
    check(refusals(p.took(list([0]), from: ipad, now: 0)) == [.locked], "locked: refused locked")
    _ = p.update(Policy.Mac(on: true, canMake: true, lock: .offConsole), now: 0)
    check(refusals(p.took(list([0]), from: ipad, now: 0)) == [.offConsole] && p.status(ipad)?.why == .offConsole, "off console: refused offConsole")
    _ = p.update(Policy.Mac(on: true, canMake: true), now: 0)
    _ = p.update(peers: [ipad: peer("iPad", key: "K1", paired: false)], now: 0)
    let e = p.took(list([0]), from: ipad, now: 0)
    check(refusals(e) == [.unpaired] && lines(e) == ["Controllers: refused from iPad: not paired."], "unpaired: refused, with one line")
    check(lines(p.took(states(PadState(slot: 0)), from: ipad, now: 0)).isEmpty, "the unpaired line once per change")
    _ = p.update(peers: [ipad: peer("iPad", key: nil, paired: true)], now: 0)
    check(refusals(p.took(list([0]), from: ipad, now: 0)) == [.unpaired], "a session with no key is never taken")
    check(refusals(p.took(list([0]), from: phone, now: 0)) == [.unpaired], "a session the Mac does not know is unpaired")
    check(p.players.isEmpty, "nothing refused made a player")
}

// MARK: Players

do {
    var p = ready()
    let e = p.took(list([0, 1], names: ["Xbox Wireless Controller", "DualSense"]), from: ipad, now: 1)
    check(made(e) == [1, 2], "two controllers: players 1 and 2, got \(made(e))")
    check(lines(e) == ["Controllers: iPad’s Xbox Wireless Controller is player 1.", "Controllers: iPad’s DualSense is player 2."], "their lines: \(lines(e))")
    check(p.status(ipad) == PadStatus(state: .on, players: [PadStatus.Player(slot: 0, player: 1), PadStatus.Player(slot: 1, player: 2)]),
          "the device hears on, with its players")
    check(PadCopy.playerWords(p.players[1]) == "2: iPad (DualSense)", "the Settings words of a player")
    _ = p.update(peers: [ipad: peer("iPad", key: "K1"), phone: peer("iPhone", key: "K2")], now: 1)
    check(made(p.took(list([0, 1]), from: phone, now: 1)) == [3, 4], "the iPhone's two: players 3 and 4")
    let fifth = p.took(list([0, 1, 2]), from: phone, now: 2)
    check(made(fifth).isEmpty && p.players.count == 4, "a fifth controller is turned away")
    check(p.status(phone)?.why == .full && p.status(ipad)?.why == .on, "its device hears full; the other on")
    let gone = p.took(list([1]), from: ipad, now: 3)
    check(removed(gone) == [1], "a slot missing from a later list goes: \(removed(gone))")
    check(lines(gone) == ["Controllers: player 1 (iPad) removed."], "with its line")
    let back = p.took(list([0, 1, 2]), from: phone, now: 3)
    check(made(back) == [1], "the turned-away controller takes the free number 1: \(made(back))")
    check(p.status(phone)?.why == .on, "and its device hears on")
    check(Set(p.players.map(\.number)) == [1, 2, 3, 4], "four players, numbered 1–4")
    check(made(p.took(list([0, 1, 2]), from: phone, now: 4)).isEmpty, "the same list again makes nothing")
}

// MARK: Reports and taps

do {
    var p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    var e = p.took(states(PadState(slot: 0, held: [.south], lx: 100)), from: ipad, now: 0.01)
    check(reports(e).map(\.0) == [1] && reports(e).first?.1 == PadState(slot: 0, held: [.south], lx: 100), "a state: one report")
    check(reports(p.took(states(PadState(slot: 0, held: [.south], lx: 100)), from: ipad, now: 0.02)).isEmpty, "the same state again: none")
    e = p.took(states(PadState(slot: 0, held: [.south], tapped: [.east], lx: 100)), from: ipad, now: 0.03)
    let r = reports(e).map(\.1.held)
    check(r == [[.south, .east], [.south]], "a tap: down, then up; the state itself unchanged after: \(r.map(\.rawValue))")
    check(reports(e).allSatisfy { $0.1.tapped.isEmpty }, "no report carries tapped")
    e = p.took(states(PadState(slot: 0, held: [.north], tapped: [.north])), from: ipad, now: 0.04)
    check(reports(e).map(\.1.held) == [[.north], [], [.north]], "pressed, let go and pressed again: down, up, down: \(reports(e).map(\.1.held.rawValue))")
    e = p.took(states(PadState(slot: 0, tapped: [.home])), from: ipad, now: 0.05)
    check(reports(e).map(\.1.held) == [[.home], []], "a tap from rest: down, then up")
    check(reports(p.took(states(PadState(slot: 3, held: [.west])), from: ipad, now: 0.06)).map(\.0) == [2],
          "a state for a slot no list named makes a player too")
}

// MARK: The watchdog

do {
    var p = ready()
    _ = p.took(list([0, 1]), from: ipad, now: 0)
    _ = p.took(states(PadState(slot: 0, held: [.south]), PadState(slot: 1)), from: ipad, now: 0)
    check(p.tick(now: 0.99).isEmpty, "nothing before a second")
    let e = p.tick(now: 1.0)
    check(reports(e).map(\.0) == [1] && reports(e).first?.1.isNeutral == true, "a second of silence: the holding player let go: \(reports(e).map(\.0))")
    check(lines(e) == ["Controllers: player 1 (iPad) heard nothing for 1 s; every button let go."], "with one line")
    check(p.tick(now: 5).isEmpty, "once only")
    _ = p.took(states(PadState(slot: 0, ly: 30000)), from: ipad, now: 6)
    check(reports(p.tick(now: 7)).count == 1, "a stick held counts; a new state rearms it")
    _ = p.took(states(PadState(slot: 0, ly: 3000)), from: ipad, now: 8)
    check(p.tick(now: 9.5).isEmpty, "a stick at rest (under 10 %) is left alone")
}

// MARK: Leaving, the grace, pairing removed

do {
    var p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    _ = p.took(states(PadState(slot: 0, held: [.south])), from: ipad, now: 0)
    var e = p.update(peers: [:], now: 1)
    check(reports(e).map(\.0) == [1] && reports(e)[0].1.isNeutral, "its session gone: the player let go")
    check(removed(e).isEmpty && p.players.count == 1, "and kept")
    check(lines(e) == ["Controllers: iPad left; player 1 goes in 10 s."], "with its line: \(lines(e))")
    check(p.tick(now: 10.9).isEmpty, "kept until 10 s")
    // The same key comes back on a new connection (a move): the same number, no make.
    _ = p.update(peers: [ipadAgain: peer("iPad", key: "K1")], now: 5)
    e = p.took(list([0]), from: ipadAgain, now: 5)
    check(made(e).isEmpty && p.players.first?.number == 1 && p.players.first?.session == ipadAgain, "a reconnect within 10 s keeps player 1")
    check(removed(p.tick(now: 30)).isEmpty, "a rebound player is not removed by the old grace")
    check(p.players.count == 1, "still there")
    e = p.update(peers: [:], now: 40)
    check(removed(p.tick(now: 49.9)).isEmpty, "gone again: kept 10 s")
    e = p.tick(now: 50)
    check(removed(e) == [1] && p.players.isEmpty, "after 10 s: removed")
    // A pairing removed: at once.
    p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    e = p.update(peers: [ipad: peer("iPad", key: "K1", paired: false)], now: 1)
    check(removed(e) == [1] && p.players.isEmpty, "its pairing removed: its player goes at once")
    check(p.status(ipad)?.why == .unpaired, "and it hears unpaired")
}

// MARK: The switch and the lock

do {
    var p = ready()
    _ = p.update(peers: [ipad: peer("iPad", key: "K1"), phone: peer("iPhone", key: "K2")], now: 0)
    _ = p.took(list([0]), from: ipad, now: 0)
    _ = p.took(list([0]), from: phone, now: 0)
    _ = p.took(states(PadState(slot: 0, held: [.south])), from: ipad, now: 0)
    var e = p.update(Policy.Mac(on: true, canMake: true, lock: .screenLocked), now: 1)
    check(reports(e).map(\.0) == [1] && removed(e).isEmpty, "a locked screen: the holding player let go, none removed")
    check(lines(e) == [PadCopy.lockedLine], "one line")
    check(refusals(p.took(states(PadState(slot: 0, held: [.east])), from: ipad, now: 1.1)) == [.locked], "states refused while locked")
    check(p.tick(now: 3).isEmpty, "the watchdog has nothing to let go while locked")
    e = p.update(Policy.Mac(on: true, canMake: true, lock: .unlocked), now: 4)
    check(e.isEmpty, "the unlock itself does nothing")
    check(reports(p.took(states(PadState(slot: 0, held: [.east])), from: ipad, now: 4.1)).count == 1, "the next state after the unlock counts")
    e = p.update(Policy.Mac(on: true, canMake: true, lock: .offConsole), now: 5)
    check(removed(e).sorted() == [1, 2] && p.players.isEmpty, "off console: every player removed")
    check(lines(e) == ["Controllers: another user is on this Mac’s screen; players 1 and 2 removed."], "its line: \(lines(e))")
    p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    e = p.update(Policy.Mac(on: false, canMake: true), now: 1)
    check(removed(e) == [1] && p.players.isEmpty, "the switch off: every player removed")
    p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    e = p.update(Policy.Mac(on: true, canMake: false), now: 1)
    check(removed(e) == [1], "unable: every player removed")
}

// MARK: Rates and status

do {
    var p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    var dropped = 0
    for i in 0..<1020 { if p.took(states(PadState(slot: 0, lx: Int16(i))), from: ipad, now: 10.5) == [.rateDropped] { dropped += 1 } }
    check(dropped == 20, "1,000 states a second, the rest dropped: \(dropped)")
    check(p.took(states(PadState(slot: 0, lx: -5)), from: ipad, now: 11.0) != [.rateDropped], "the next second counts again")
    var listsDropped = 0
    for _ in 0..<12 { if p.took(list([0]), from: ipad, now: 20.2) == [.rateDropped] { listsDropped += 1 } }
    check(listsDropped == 2, "10 lists a second, the rest dropped: \(listsDropped)")
    _ = p.update(peers: [ipad: peer("iPad", key: "K1"), phone: peer("iPhone", key: "K2", takes: false)], now: 21)
    check(p.status(phone) == nil, "a device whose hello did not say gamepads hears nothing")
}

// MARK: Words

check(PadCopy.list([2]) == "player 2" && PadCopy.list([3, 1]) == "players 1 and 3" && PadCopy.list([1, 2, 4]) == "players 1, 2 and 4", "the players' list")
check(PadCopy.leftLine(device: "iPad", players: [1, 2]) == "Controllers: iPad left; players 1 and 2 go in 10 s.", "the leaving line for two")
check(PadCopy.couldNotMakeLine(code: "no entitlement") == "Controllers: couldn’t make a game controller (no entitlement).", "the failing line")

// MARK: Random lives

do {
    var rng = SystemRandomNumberGenerator()
    let conns = (0..<6).map { _ in Connection() }
    let ids = conns.map(ObjectIdentifier.init)
    for life in 0..<3000 {
        var p = Policy()
        var mac = Policy.Mac(on: true, canMake: true, lock: .unlocked)
        _ = p.update(mac, now: 0)
        // Three devices (keys), each on one of two connections (a reconnect moves it).
        var on: [Int: Int] = [:]   // device → connection index
        var paired = [true, true, Bool.random(using: &rng)]
        var live: Set<Int> = []    // made, not removed
        var lastState: [Int: PadState] = [:]
        var now = 0.0
        func push() -> [Effect] {
            var peers: [ObjectIdentifier: Policy.Peer] = [:]
            for (d, ci) in on { peers[ids[ci]] = peer("D\(d)", key: "K\(d)", paired: paired[d]) }
            return p.update(peers: peers, now: now)
        }
        func judge(_ e: [Effect], _ what: String) -> Bool {
            for x in e {
                switch x {
                case .make(let n):
                    if live.contains(n) || !(1...4).contains(n) { check(false, "life \(life): \(what): player \(n) made twice or out of range"); return false }
                    live.insert(n)
                case .remove(let n):
                    if !live.contains(n) { check(false, "life \(life): \(what): player \(n) removed without being made"); return false }
                    live.remove(n); lastState[n] = nil
                case .report(let n, let s):
                    if !live.contains(n) { check(false, "life \(life): \(what): a report for player \(n), not made"); return false }
                    if mac.lock != .unlocked && !s.isNeutral { check(false, "life \(life): \(what): a press reported while locked"); return false }
                    lastState[n] = s
                default: break
                }
            }
            if live.count > 4 || Set(p.players.map(\.number)) != live {
                check(false, "life \(life): \(what): players \(p.players.map(\.number)) against made \(live.sorted())"); return false
            }
            for pl in p.players where lastState[pl.number] != nil && lastState[pl.number] != pl.state {
                check(false, "life \(life): \(what): player \(pl.number)'s last report is not its state"); return false
            }
            return true
        }
        var ok = true
        for _ in 0..<40 where ok {
            now += Double.random(in: 0...1.5, using: &rng)
            let d = Int.random(in: 0..<3, using: &rng)
            switch Int.random(in: 0..<12, using: &rng) {
            case 0, 1:
                if on[d] == nil { on[d] = d * 2 + Int.random(in: 0...1, using: &rng); ok = judge(push(), "join") }
            case 2:
                on[d] = nil; ok = judge(push(), "leave")
            case 3:
                if let ci = on[d] { on[d] = ci % 2 == 0 ? ci + 1 : ci - 1; ok = judge(push(), "reconnect") }
            case 4:
                if Int.random(in: 0..<4, using: &rng) == 0 { paired[d].toggle(); ok = judge(push(), "pairing") }
            case 5:
                if let ci = on[d] {
                    let slots = (0..<4).filter { _ in Bool.random(using: &rng) }
                    ok = judge(p.took(list(slots), from: ids[ci], now: now), "list")
                }
            case 6, 7, 8:
                if let ci = on[d] {
                    let slots = Array(Set((0..<Int.random(in: 1...2, using: &rng)).map { _ in UInt8.random(in: 0...3, using: &rng) }))
                    let pads = slots.map { PadState(slot: $0, held: PadButtons(rawValue: UInt32.random(in: 0...0xF, using: &rng)),
                                                    tapped: PadButtons(rawValue: UInt32.random(in: 0...0x3, using: &rng)),
                                                    lx: Int16.random(in: -32767...32767, using: &rng)) }
                    ok = judge(p.took(PadStates(seq: 1, pads: pads), from: ids[ci], now: now), "states")
                }
            case 9:
                mac.lock = [.unlocked, .unlocked, .screenLocked, .offConsole].randomElement(using: &rng)!
                ok = judge(p.update(mac, now: now), "lock")
            case 10:
                if Int.random(in: 0..<5, using: &rng) == 0 { mac.on.toggle(); ok = judge(p.update(mac, now: now), "switch") }
            default:
                ok = judge(p.tick(now: now), "tick")
            }
        }
        if !ok { break }
        // Everything goes at the end.
        if !judge(p.removeAll(), "removeAll") || !live.isEmpty { check(false, "life \(life): removeAll left \(live.sorted())"); break }
    }
}

// MARK: PadReports against a descriptor reader of the check's own

struct Field { var physical = [0, 0]; var unit = 0; var usagePage: Int; var usages: [Int]; var size: Int; var count: Int; var constant: Bool; var signedMin: Int; var max: Int; var null: Bool; var bitOffset: Int }

func readDescriptor(_ d: [UInt8]) -> (fields: [Field], reportBits: Int, reportID: Int?, balanced: Bool) {
    var i = 0, page = 0, usages: [Int] = [], umin = -1, umax = -1, size = 0, count = 0, lmin = 0, lmax = 0, depth = 0, physical = [0, 0], unit = 0
    var fields: [Field] = [], bits = 0, id: Int? = nil
    while i < d.count {
        let b = d[i]; let n = [0, 1, 2, 4][Int(b & 3)]; let tag = b & 0xFC
        guard i + n < d.count || n == 0 else { return ([], 0, nil, false) }
        var u = 0; for k in 0..<n { u |= Int(d[i + 1 + k]) << (8 * k) }
        let s = n == 1 ? Int(Int8(bitPattern: UInt8(u))) : n == 2 ? Int(Int16(bitPattern: UInt16(u))) : n == 4 ? Int(Int32(bitPattern: UInt32(u))) : 0
        switch tag {
        case 0x04: page = u
        case 0x08: usages.append(u)
        case 0x18: umin = u
        case 0x28: umax = u
        case 0x74: size = u
        case 0x94: count = u
        case 0x14: lmin = s
        case 0x34: physical[0] = s
        case 0x44: physical[1] = s
        case 0x64: unit = u
        case 0x24: lmax = s                // signed, as HID 1.11 reads it: 0xFFFF in two bytes is −1
        case 0x84: id = u
        case 0xA0: depth += 1; usages = []; umin = -1; umax = -1     // a main item: the local items end with it
        case 0xC0: depth -= 1
        case 0x80:
            var us = usages
            if us.isEmpty, umin >= 0 { us = Array(umin...umax) }
            fields.append(Field(physical: physical, unit: unit, usagePage: page, usages: us, size: size, count: count, constant: u & 1 == 1,
                                signedMin: lmin, max: lmax, null: u & 0x40 != 0, bitOffset: bits))
            bits += size * count
            usages = []; umin = -1; umax = -1
        default: break
        }
        i += 1 + n
    }
    return (fields, bits, id, depth == 0)
}

func value(_ r: [UInt8], bit: Int, size: Int, signed: Bool) -> Int {
    var v = 0
    for k in 0..<size where (r[1 + (bit + k) / 8] >> UInt8((bit + k) % 8)) & 1 == 1 { v |= 1 << k }
    if signed, size < 64, v & (1 << (size - 1)) != 0 { v -= 1 << size }
    return v
}

/// A report read back through the descriptor as a state.
func decode(_ r: [UInt8], _ fields: [Field]) -> PadState? {
    var s = PadState(slot: 0)
    for f in fields where !f.constant {
        for k in 0..<f.count {
            let usage = f.usages.count == f.count ? f.usages[k] : f.usages[min(k, f.usages.count - 1)]
            let v = value(r, bit: f.bitOffset + k * f.size, size: f.size, signed: f.signedMin < 0)
            if f.usagePage == 9 {
                if v == 1, let b = PadReports.buttonOrder[usage - 1] { s.held.insert(b) }
            } else if usage == 0x39 {
                let dirs: [PadButtons] = [[.up], [.up, .right], [.right], [.down, .right], [.down], [.down, .left], [.left], [.up, .left]]
                if v <= f.max { s.held.formUnion(dirs[v]) }
            } else {
                switch usage {
                case 0x30: s.lx = Int16(v)
                case 0x31: s.ly = Int16(-v)
                case 0x32: s.rx = Int16(v)
                case 0x33: s.ry = Int16(-v)
                case 0x34: s.lt = UInt16(v)
                case 0x35: s.rt = UInt16(v)
                default: return nil
                }
            }
        }
    }
    return s
}

let desc = readDescriptor(PadReports.descriptor)
check(desc.balanced, "the descriptor's collections close")
check(desc.reportID == 1 && Int(PadReports.reportID) == 1, "report ID 1")
check(desc.reportBits == 16 * 8 && PadReports.reportLength == 17, "16 bytes after the ID, 17 with it: \(desc.reportBits) bits")
let buttons = desc.fields.first { $0.usagePage == 9 }
let pressed = PadReports.buttonOrder.compactMap { $0 }
check(buttons?.count == 22 && buttons?.usages == Array(1...22) && buttons?.size == 1 && PadReports.buttonOrder.count == 22 && pressed.count == 18
      && Set(pressed.map(\.rawValue)).count == 18, "22 places, one bit each, 18 of them buttons, each a different one")
let hat = desc.fields.first { $0.usages == [0x39] }
check(hat?.size == 4 && hat?.null == true && hat?.max == 7, "the hat: 4 bits, 0–7, a null state")
let axes = desc.fields.first { $0.usages == PadReports.axisOrder.map { Int($0.usage) } }
check(axes?.size == 16 && axes?.count == 6 && axes?.signedMin == -32767 && axes?.max == 32767, "six signed 16-bit axes, ±32767: \(String(describing: axes))")
check(zip(PadReports.axisOrder, PadReports.axisOrder.dropFirst()).allSatisfy { $0.usage < $1.usage }, "the axes' usages rise: ordered by usage they keep their places")
// The hat's degrees are the hat's alone: the axes' physical range is none (0 to 0, as the logical), so a push reads as it is.
check(hat?.physical == [0, 315] && hat?.unit == 0x14, "the hat in degrees")
check(axes?.physical == [0, 0] && axes?.unit == 0, "the axes not in the hat's degrees: \(String(describing: axes))")
check(PadReports.version == 2, "the places' version")
check(PadReports.vendorID == 0x1209 && PadReports.productID == 0x0001, "pid.codes' test IDs, never another company's")

func roundTrip(_ s: PadState) -> Bool {
    let r = PadReports.report(for: s)
    guard r.count == PadReports.reportLength, r[0] == 1, let back = decode(r, desc.fields) else { return false }
    var want = s
    want.slot = 0; want.tapped = []
    want.held = want.held.intersection(.known)
    // Opposite directions cancel on the hat.
    if want.held.contains(.up) && want.held.contains(.down) { want.held.subtract([.up, .down]) }
    if want.held.contains(.left) && want.held.contains(.right) { want.held.subtract([.left, .right]) }
    func held(_ v: Int16) -> Int16 { max(-32767, v) }
    want.lt >>= 1; want.rt >>= 1
    want.lx = held(want.lx); want.ly = held(want.ly); want.rx = held(want.rx); want.ry = held(want.ry)
    return back == want
}

check(PadReports.report(for: .neutral(slot: 0)) == [1, 0, 0, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "neutral: no button, the hat's null, all zero")
check(PadReports.report(for: PadState(slot: 0, held: [.south]))[1] == 1, "the bottom face button is button 1")
check(PadReports.report(for: PadState(slot: 0, held: [.mute]))[3] == 0x20, "Mute is button 22")
check(PadReports.report(for: PadState(slot: 0, ly: 32767))[7...8] == [0x01, 0x80], "a stick pushed up reads −32767 on HID's Y (downwards)")
check(PadReports.report(for: PadState(slot: 0, lx: 1))[5...6] == [0x01, 0x00], "little endian")
for (held, hatValue) in [([PadButtons.up], 0), ([.up, .right], 1), ([.right], 2), ([.down, .right], 3), ([.down], 4), ([.down, .left], 5),
                         ([.left], 6), ([.up, .left], 7), ([.up, .down], 8), ([.left, .right], 8), ([.up, .down, .left], 6)] as [([PadButtons], UInt8)] {
    let h = PadButtons(held)
    check(PadReports.hat(h) == hatValue, "the hat for \(h.rawValue): \(PadReports.hat(h)), want \(hatValue)")
}
for s in [PadState(slot: 0, held: [.south, .east, .home, .paddle4, .touchpad], lx: -32767, ly: 12, rx: 32767, ry: -32767, lt: 65535, rt: 7),
          PadState(slot: 2, held: [.up, .left], tapped: [.north], lx: -32768, ly: -32768)] {
    check(roundTrip(s), "a scripted state reads back through the descriptor: \(s)")
}
do {
    var rng = SystemRandomNumberGenerator()
    for _ in 0..<20_000 {
        let s = PadState(slot: UInt8.random(in: 0...3, using: &rng), held: PadButtons(rawValue: UInt32.random(in: 0...UInt32.max, using: &rng)),
                         tapped: PadButtons(rawValue: UInt32.random(in: 0...UInt32.max, using: &rng)),
                         lx: .random(in: .min ... .max, using: &rng), ly: .random(in: .min ... .max, using: &rng),
                         rx: .random(in: .min ... .max, using: &rng), ry: .random(in: .min ... .max, using: &rng),
                         lt: .random(in: 0 ... .max, using: &rng), rt: .random(in: 0 ... .max, using: &rng))
        if !roundTrip(s) { check(false, "a random state does not read back: \(s)"); break }
    }
}
check(PadReports.hex([1, 0xAB]) == "01ab", "TEST ONLY's hex")

// MARK: What a reader without a map for the controller makes of it (Noah, 2026-12-23)

/// Such a reader (a game engine's joystick code) knows buttons and axes only by their place: the buttons in the order of
/// their usages, the axes likewise, each place with the name a game pad has there. Written out here on its own.
let buttonPlaces = ["A", "B", "X", "Y", "View", "Home", "Menu", "L3", "R3", "LB", "RB", "up", "down", "left", "right", "Share", "P1", "P3", "P2", "P4", "Touchpad", "Mute"]
let axisPlaces = ["left x", "left y", "right x", "right y", "LT", "RT"]
struct Reading: Equatable { var buttons: Set<String> = []; var axes: [String: Double] = [:]; var hat = 8 }
func byPlace(_ r: [UInt8]) -> Reading {
    var out = Reading(), buttons: [(Int, Int)] = [], axes: [(Int, Int, Field)] = []
    for f in desc.fields where !f.constant { for (k, usage) in f.usages.enumerated() {
        let v = value(r, bit: f.bitOffset + k * f.size, size: f.size, signed: f.signedMin < 0)
        if f.usagePage == 9 { buttons.append((usage, v)) } else if usage == 0x39 { out.hat = v } else { axes.append((usage, v, f)) }
    }}
    for (place, b) in buttons.sorted(by: { $0.0 < $1.0 }).enumerated() where b.1 == 1 { out.buttons.insert(buttonPlaces[place]) }
    for (place, a) in axes.sorted(by: { $0.0 < $1.0 }).enumerated() {
        out.axes[axisPlaces[place]] = 2 * Double(a.1 - a.2.signedMin) / Double(a.2.max - a.2.signedMin) - 1
    }
    return out
}
/// The whole way: the device's state in a message, read by the Mac, through its rules, into the report, by place.
var throughMac = GamepadHostPolicy()
let throughSession = ObjectIdentifier(NSObject.self)
_ = throughMac.update(.init(on: true, canMake: true, lock: .unlocked), now: 0)
_ = throughMac.update(peers: [throughSession: .init(name: "Phone", paired: true, key: "k", takes: true)], now: 0)
func through(_ s: PadState, now: Double) -> [Reading] {
    guard let bytes = PadStates(seq: 1, pads: [s]).encoded(), case .states(let read) = Gamepad.read(bytes) else { return [] }
    return throughMac.took(read, from: throughSession, now: now).compactMap { if case .report(_, let state) = $0 { return byPlace(PadReports.report(for: state)) } else { return nil } }
}
var clock = 0.0
_ = through(.neutral(slot: 0), now: clock)
do {
    let rest = byPlace(PadReports.report(for: .neutral(slot: 0)))
    check(rest.buttons.isEmpty && rest.hat == 8 && rest.axes.count == 6 && rest.axes.values.allSatisfy { $0 == 0 }, "at rest: every axis in its middle, the triggers too: \(rest)")
    let names: [(PadButtons, String)] = [(.south, "A"), (.east, "B"), (.west, "X"), (.north, "Y"), (.leftShoulder, "LB"), (.rightShoulder, "RB"),
                                         (.leftStick, "L3"), (.rightStick, "R3"), (.menu, "Menu"), (.view, "View"), (.home, "Home"), (.share, "Share"),
                                         (.paddle1, "P1"), (.paddle2, "P2"), (.paddle3, "P3"), (.paddle4, "P4"), (.touchpad, "Touchpad"), (.mute, "Mute")]
    for (button, name) in names {
        clock += 0.01
        let down = through(PadState(slot: 0, held: button), now: clock)
        check(down.count == 1 && down[0].buttons == [name] && down[0].hat == 8, "\(name) reads as \(name): \(down)")
        clock += 0.01
        check(through(.neutral(slot: 0), now: clock).last?.buttons == [], "\(name) let go")
        check(PadWatch.name(button) == name, "\(name) in the log")
    }
    for (i, way) in ([.up, [.up, .right], .right, [.down, .right], .down, [.down, .left], .left, [.up, .left]] as [PadButtons]).enumerated() {
        clock += 0.01
        let r = through(PadState(slot: 0, held: way), now: clock)
        check(r.last?.hat == i && r.last?.buttons == [], "the D-pad's way \(i): the hat alone, no button beside it")
    }
    // The sticks and triggers from rest to full, a hundredth at a time: each push its own value, as pushed, on its own axis.
    for (axis, make) in [("left x", { PadState(slot: 0, lx: PadState.axis($0)) }), ("left y", { PadState(slot: 0, ly: PadState.axis(-$0)) }),
                         ("right x", { PadState(slot: 0, rx: PadState.axis($0)) }), ("right y", { PadState(slot: 0, ry: PadState.axis(-$0)) }),
                         ("LT", { PadState(slot: 0, lt: PadState.trigger($0)) }), ("RT", { PadState(slot: 0, rt: PadState.trigger($0)) })] as [(String, (Double) -> PadState)] {
        for step in 1...100 {
            clock += 0.01
            let want = Double(step) / 100, r = through(make(want), now: clock).last
            check(abs((r?.axes[axis] ?? 9) - want) < 0.001, "\(axis) pushed \(want): \(String(describing: r?.axes[axis]))")
            check(r?.axes.filter { $0.key != axis }.values.allSatisfy { $0 == 0 } == true, "\(axis) pushed: the others at rest")
        }
    }
    clock += 0.01
    _ = through(.neutral(slot: 0), now: clock)
    // Held: a stick half way, up right on the D-pad, LB, RT for 20 s, the device's beats every 250 ms (every other one lost
    // too): one report as it goes down, not one more until it is let go.
    for beat in [0.25, 0.5] {
        let hold = PadState(slot: 0, held: [.leftShoulder, .up, .right], lx: 16000, rt: 65535)
        clock += 0.01
        check(through(hold, now: clock).count == 1, "held: one report as it goes down")
        var more = 0
        let end = clock + 20
        var next = clock + beat, tick = clock + 0.1
        while clock < end {
            clock = min(next, tick)
            if clock == next { more += through(hold, now: clock).count; next += beat }
            if clock == tick { more += throughMac.tick(now: clock).count; tick += 0.1 }
        }
        check(more == 0 && throughMac.players.first?.state == hold, "held for 20 s, a beat every \(beat) s: nothing let go, nothing made up (\(more))")
        clock += 0.01
        let up = through(.neutral(slot: 0), now: clock)
        check(up.count == 1 && up[0].buttons == [] && up[0].hat == 8 && up[0].axes.values.allSatisfy { $0 == 0 }, "let go: one report, at rest")
    }
}

// MARK: PadWatch: each element in the log as it changes
do {
    var w = PadWatch()
    let me = "Controllers: player 1: "
    check(PadWatch.key == "SillControllerLog" && !UserDefaults(suiteName: "gamepad-host-check-\(getpid())")!.bool(forKey: PadWatch.key), "off unless set")
    check(w.lines(1, .neutral(slot: 0), now: 0) == [], "at rest: nothing")
    check(w.lines(1, PadState(slot: 0, held: [.leftShoulder]), now: 1) == [me + "LB down (button 10)"], "LB down")
    check(w.lines(1, PadState(slot: 0, held: [.leftShoulder, .menu]), now: 1.5) == [me + "Menu down (button 7)"], "Menu down beside it")
    check(w.lines(1, PadState(slot: 0, held: [.menu]), now: 2.25) == [me + "LB up after 1.25 s (button 10)"], "LB up, how long it was held")
    check(w.lines(1, PadState(slot: 0), now: 2.5) == [me + "Menu up after 1.00 s (button 7)"], "Menu up")
    check(w.lines(1, PadState(slot: 0, held: [.up]), now: 3) == [me + "D-pad up (hat 0)"], "the D-pad")
    check(w.lines(1, PadState(slot: 0, held: [.up, .right]), now: 4) == [me + "D-pad up right (hat 1)"], "slid")
    check(w.lines(1, PadState(slot: 0), now: 5) == [me + "D-pad let go after 2.00 s"], "let go, held since the first direction")
    check(w.lines(1, PadState(slot: 0, lx: 13762, ly: -3277), now: 6) == [me + "left stick 0.42 −0.10 · right stick 0.00 0.00 · LT 0.00 RT 0.00"], "a stick")
    check(w.lines(1, PadState(slot: 0, lx: 20000), now: 6.1) == [], "at most every quarter of a second")
    check(w.lines(1, PadState(slot: 0, lx: 32767, rt: 65535), now: 6.3) == [me + "left stick 1.00 0.00 · right stick 0.00 0.00 · LT 0.00 RT 1.00"], "then the newest")
    check(w.lines(1, PadState(slot: 0), now: 6.35) == [me + "left stick 0.00 0.00 · right stick 0.00 0.00 · LT 0.00 RT 0.00"], "coming to rest at once")
    check(w.lines(2, PadState(slot: 1, held: [.leftStick]), now: 7) == ["Controllers: player 2: L3 down (button 8)"], "another player on its own")
    w.forget(2)
    check(w.lines(2, PadState(slot: 1), now: 8) == [], "a player gone is forgotten")
}

print(failures == 0 ? "gamepad-host: all \(checks) checks passed" : "gamepad-host: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
