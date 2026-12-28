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
    let gone = p.took(list([1], names: ["DualSense"]), from: ipad, now: 3)
    check(removed(gone).isEmpty && p.players.count == 4, "a slot missing from a later list stays, while its device is connected: \(removed(gone))")
    check(lines(gone) == ["Controllers: player 1 (iPad) has no controller now; let go, and kept while the device is connected."], "with its line: \(lines(gone))")
    check(p.status(ipad)?.players == [PadStatus.Player(slot: 1, player: 2)] && p.playing.map(\.number) == [2, 3, 4], "its device and Settings hear of the others alone")
    let back = p.took(list([0, 1, 2]), from: phone, now: 3)
    check(removed(back) == [1] && made(back) == [1], "the turned-away controller takes the unused player's place: \(removed(back)), \(made(back))")
    check(p.status(phone)?.why == .on, "and its device hears on")
    check(Set(p.players.map(\.number)) == [1, 2, 3, 4], "four players, numbered 1–4")
    check(made(p.took(list([0, 1, 2]), from: phone, now: 4)).isEmpty, "the same list again makes nothing")
}

// MARK: Combine Controllers (Noah, 2026-12-24: "Make it a toggle in controller settings off by default")

do {
    func one(_ names: [String]) -> PadList { PadList(pads: [PadList.Pad(slot: 0, kind: "other", name: "Combined Controllers", parts: names)], combined: true) }
    var p = ready()
    _ = p.update(peers: [ipad: peer("iPad", key: "K1"), phone: peer("iPhone", key: "K2")], now: 0)
    _ = p.took(list([0, 1], names: ["Touch Controller", "Xbox Wireless Controller"]), from: ipad, now: 0)
    _ = p.took(list([1]), from: phone, now: 0)
    _ = p.took(states(PadState(slot: 0, held: .south), PadState(slot: 1, held: .east)), from: ipad, now: 0.1)
    var e = p.took(one(["Touch Controller", "Xbox Wireless Controller"]), from: ipad, now: 0.2)
    check(removed(e).isEmpty && made(e).isEmpty, "turned on in a game: no controller disconnects: \(removed(e))")
    check(reports(e).map(\.0) == [2] && reports(e)[0].1.isNeutral, "the second one is let go: \(reports(e))")
    check(p.playing.map(PadCopy.playerWords) == ["1: iPad (Touch Controller + Xbox Wireless Controller)", "3: iPhone (Xbox Wireless Controller)"], "Settings: one player, of both; another device's untouched: \(p.playing.map(PadCopy.playerWords))")
    check(lines(e) == ["Controllers: player 2 (iPad) has no controller now; let go, and kept while the device is connected.", "Controllers: iPad’s Touch Controller + Xbox Wireless Controller is player 1."], "the log: \(lines(e))")
    check(p.status(ipad)?.players == [PadStatus.Player(slot: 0, player: 1)], "the device hears of its one player")
    check(p.took(one(["Touch Controller", "Xbox Wireless Controller"]), from: ipad, now: 0.3).isEmpty, "the same list again: nothing")
    e = p.took(PadList(pads: [PadList.Pad(slot: 0, name: "Xbox Wireless Controller")], combined: true), from: ipad, now: 0.4)
    check(removed(e).isEmpty && made(e).isEmpty && lines(e) == ["Controllers: iPad’s Xbox Wireless Controller is player 1."], "one of the two gone: the same player, and its name: \(lines(e))")
    e = p.took(PadList(pads: [], combined: true), from: ipad, now: 0.5)
    check(removed(e).isEmpty && p.players.count == 3 && p.playing.map(\.number) == [3], "the last one gone: kept while the device is connected, as ever")
    e = p.took(one(["Touch Controller", "DualSense"]), from: ipad, now: 0.6)
    check(made(e).isEmpty && lines(e) == ["Controllers: iPad’s Touch Controller + DualSense is player 1."], "back: said once: \(lines(e))")
    e = p.took(list([0, 1], names: ["Touch Controller", "DualSense"]), from: ipad, now: 0.7)
    check(made(e).isEmpty && removed(e).isEmpty && p.playing.map(PadCopy.playerWords) == ["1: iPad (Touch Controller)", "2: iPad (DualSense)", "3: iPhone (Xbox Wireless Controller)"],
          "turned off: each its own player again, the very one it was: \(p.playing.map(PadCopy.playerWords))")
    e = p.took(list([0]), from: ipad, now: 0.8)
    check(removed(e).isEmpty, "not combined: a missing slot is kept, as ever")
    e = p.took(one(["Touch Controller", "DualSense"]), from: ipad, now: 0.9)
    check(removed(e).isEmpty && p.players.count == 3, "a player that is only kept stays so: \(removed(e))")
}

do {
    // Nothing pressed or moved yet, so no game is played with them: the others go, and a game started now sees one controller.
    let one = PadList(pads: [PadList.Pad(slot: 0, name: "Combined Controllers")], combined: true)
    var p = ready()
    _ = p.update(peers: [ipad: peer("iPad", key: "K1"), phone: peer("iPhone", key: "K2")], now: 0)
    _ = p.took(list([0, 1]), from: ipad, now: 0)
    _ = p.took(list([0]), from: phone, now: 0)
    _ = p.took(states(PadState(slot: 0), PadState(slot: 1, lx: 900)), from: ipad, now: 0.1)
    _ = p.took(states(PadState(slot: 0, held: .south)), from: phone, now: 0.1)
    var e = p.took(one, from: ipad, now: 0.2)
    check(removed(e) == [2] && made(e).isEmpty && p.playing.map(\.number) == [1, 3], "before any press: the second one goes at once, whatever another device pressed: \(removed(e))")
    // The one player's last controller gone before any press: it is kept while the device is connected, as ever.
    p = ready()
    _ = p.took(one, from: ipad, now: 0)
    e = p.took(PadList(pads: [], combined: true), from: ipad, now: 0.1)
    check(removed(e).isEmpty && p.players.count == 1 && p.playing.isEmpty, "combined, its last controller gone: the one player kept: \(removed(e))")
    // A tap alone, one on the other controller and a stick are each a use.
    for press in [PadState(slot: 1, tapped: .south), PadState(slot: 0, held: .south), PadState(slot: 1, lx: 20000)] {
        p = ready()
        _ = p.took(list([0, 1]), from: ipad, now: 0)
        _ = p.took(states(press), from: ipad, now: 0.1)
        _ = p.took(states(PadState(slot: press.slot)), from: ipad, now: 0.2)
        e = p.took(one, from: ipad, now: 0.3)
        check(removed(e).isEmpty && p.players.count == 2 && p.playing.map(\.number) == [1], "pressed and let go before: none disconnects: \(removed(e))")
    }
    // A fifth controller still gets the place of one at rest.
    _ = p.update(peers: [ipad: peer("iPad", key: "K1"), phone: peer("iPhone", key: "K2")], now: 0.4)
    e = p.took(list([0, 1, 2]), from: phone, now: 0.4)
    check(removed(e) == [2] && Set(made(e)) == [2, 3, 4], "another device's controller takes the place of the one at rest: \(removed(e)), \(made(e))")
}

for used in [true, false] {
    // The device's only controller is in another slot than the first (the one before it was unplugged): it is the one player still.
    let one = PadList(pads: [PadList.Pad(slot: 0, name: "Combined Controllers")], combined: true)
    var p = ready()
    _ = p.took(list([1]), from: ipad, now: 0)
    if used { _ = p.took(states(PadState(slot: 1, held: .east)), from: ipad, now: 0.1) }
    var e = p.took(one, from: ipad, now: 0.2)
    check(made(e).isEmpty && removed(e).isEmpty && p.playing.map(\.number) == [1], "the first player is the one, whatever its slot (played: \(used)): \(made(e)), \(removed(e))")
    check(p.status(ipad)?.players == [PadStatus.Player(slot: 0, player: 1)], "and its device hears of it by the one slot")
    e = p.took(states(PadState(slot: 0, held: .east)), from: ipad, now: 0.3)
    check(reports(e).map(\.0) == (used ? [] : [1]), "what it held goes on")
    // Player 1 in slot 1 and player 2 in slot 0: player 1 is the one, and each has a slot of its own again after.
    p = ready()
    _ = p.took(list([1]), from: ipad, now: 0)
    _ = p.took(list([0, 1]), from: ipad, now: 0)
    if used { _ = p.took(states(PadState(slot: 0, held: .east)), from: ipad, now: 0.1) }
    e = p.took(one, from: ipad, now: 0.2)
    check(made(e).isEmpty && removed(e) == (used ? [] : [2]) && p.playing.map(\.number) == [1], "of two, the first (played: \(used)): \(removed(e))")
    e = p.took(list([0, 1]), from: ipad, now: 0.3)
    check(made(e) == (used ? [] : [2]) && removed(e).isEmpty && Set(p.playing.map(\.slot)) == [0, 1] && p.players.allSatisfy { $0.state.slot == $0.slot }, "each its own again: \(p.playing)")
}

// MARK: The controller stays (Noah, 2026-12-24: "First it says in Xbox one controller is connected, and then it says it's disconnected")

do {
    var p = ready()
    _ = p.took(list([0], names: ["Touch Controller"]), from: ipad, now: 0)
    _ = p.took(states(PadState(slot: 0, held: [.south])), from: ipad, now: 0.1)
    // Touch Controller off, then on again: the game's controller is let go and is the same one all along.
    var e = p.took(list([]), from: ipad, now: 0.2)
    check(removed(e).isEmpty && reports(e).map(\.0) == [1] && reports(e)[0].1.isNeutral, "off: let go, not removed")
    check(p.took(list([]), from: ipad, now: 0.3).isEmpty, "the same list again: nothing")
    var t = 0.3
    while t < 600 { t += 0.4; if !p.tick(now: t).isEmpty { check(false, "kept however long: gone at \(t)"); break } }
    check(p.players.count == 1 && p.playing.isEmpty && p.status(ipad)?.players?.isEmpty != false, "kept for ten minutes, and nobody's meanwhile")
    e = p.took(list([0], names: ["Xbox Wireless Controller"]), from: ipad, now: t)
    check(made(e).isEmpty && removed(e).isEmpty && lines(e) == ["Controllers: iPad’s Xbox Wireless Controller is player 1."], "another controller in its place: the same player: \(lines(e))")
    check(p.playing.map(PadCopy.playerWords) == ["1: iPad (Xbox Wireless Controller)"], "with its own name")
    // Off, then the device moves to another connection and still has none: kept with the device, not with the connection.
    _ = p.took(list([]), from: ipad, now: t)
    _ = p.update(peers: [ipadAgain: peer("iPad", key: "K1")], now: t)
    _ = p.took(list([]), from: ipadAgain, now: t + 1)
    check(removed(p.tick(now: t + 60)).isEmpty, "a move without a controller keeps it")
    // The device really goes: 10 s, then it goes.
    _ = p.update(peers: [:], now: t + 60)
    check(removed(p.tick(now: t + 69.9)).isEmpty && removed(p.tick(now: t + 70)) == [1] && p.players.isEmpty, "its device gone: 10 s, then removed")
    // A device whose switches are both off says nothing on a new connection (the app's GamepadPolicy.ListLedger.owed has no list for
    // it then): the player it has no controller for is kept all the same. Over a move, both connections there for a moment:
    p = ready()
    _ = p.took(list([0], names: ["Touch Controller"]), from: ipad, now: 0)
    _ = p.took(list([]), from: ipad, now: 1)
    e = p.update(peers: [ipad: peer("iPad", key: "K1"), ipadAgain: peer("iPad", key: "K1")], now: 2)
    e += p.update(peers: [ipadAgain: peer("iPad", key: "K1")], now: 3)
    check(e.isEmpty, "a move with its switches off: nothing let go, nothing said of leaving: \(lines(e))")
    t = 3
    while t < 600 { t += 0.4; if !p.tick(now: t).isEmpty { check(false, "kept over a move without a word: gone at \(t)"); break } }
    check(p.players.count == 1 && p.players.first?.session == ipadAgain, "kept over a move on which the device says nothing, with the connection it moved to")
    t = 700
    e = p.took(list([0], names: ["Touch Controller"]), from: ipadAgain, now: t)
    check(made(e).isEmpty && lines(e) == ["Controllers: iPad’s Touch Controller is player 1."], "turned on again after it: the same player: \(lines(e))")
    // And over a return within the 10 s, as silent.
    _ = p.took(list([]), from: ipadAgain, now: t)
    e = p.update(peers: [:], now: t + 1)
    check(lines(e) == ["Controllers: iPad left; player 1 goes in 10 s."], "its device gone: said: \(lines(e))")
    _ = p.update(peers: [ipad: peer("iPad", key: "K1")], now: t + 6)
    check(removed(p.tick(now: t + 60)).isEmpty && p.players.first?.session == ipad, "back within 10 s without a word: kept, with the connection it came back on")
    // Another device's connection keeps nothing of it.
    _ = p.update(peers: [phone: peer("iPhone", key: "K2")], now: t + 60)
    check(removed(p.tick(now: t + 69.9)).isEmpty && removed(p.tick(now: t + 70)) == [1], "another device's connection keeps nothing of it")
    // A player with its controller still waits for its device's word on the new connection: its list within the 10 s, or it goes.
    p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    _ = p.update(peers: [ipadAgain: peer("iPad", key: "K1")], now: 1)
    check(removed(p.tick(now: 10.9)).isEmpty && removed(p.tick(now: 11)) == [1], "a player with its controller, moved without a word: 10 s, as ever")
    // Its controller gone while its device was between two connections: the list without it on the new one keeps it.
    p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    _ = p.update(peers: [:], now: 1)
    _ = p.update(peers: [ipadAgain: peer("iPad", key: "K1")], now: 2)
    e = p.took(list([]), from: ipadAgain, now: 3)
    check(removed(e).isEmpty && removed(p.tick(now: 60)).isEmpty && p.players.count == 1, "a list without it on the new connection keeps it")
    // The Mac's switch off: at once, away or not.
    p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    _ = p.took(list([]), from: ipad, now: 1)
    e = p.update(Policy.Mac(on: false, canMake: true, lock: .unlocked), now: 2)
    check(removed(e) == [1], "the Mac's switch off removes it")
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
    _ = p.tick(now: 5.9)
    _ = p.took(states(PadState(slot: 0, ly: 30000)), from: ipad, now: 6)
    check((1...9).allSatisfy { p.tick(now: 6 + Double($0) / 10).isEmpty } && reports(p.tick(now: 7)).count == 1, "a stick held counts; a new state rearms it")
    _ = p.took(states(PadState(slot: 0, ly: 3000)), from: ipad, now: 8)
    check((0...15).allSatisfy { p.tick(now: 8 + Double($0) / 10).isEmpty }, "a stick at rest (under 10 %) is left alone")
}
// Sill itself stood still (Noah's Mac, 2026-12-24 04:37:13 to 04:37:14.5, a game starting; its sound's clock says the same 1.2 s):
// the D-pad he held was let go by the watchdog, though the device had never stopped saying it.
do {
    var p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    let held = PadState(slot: 0, held: [.up])
    for k in 0...3 { _ = p.tick(now: Double(k) / 10) }
    _ = p.took(states(held), from: ipad, now: 0.28)
    check(p.tick(now: 1.48).isEmpty && p.players[0].state == held, "a clock that stood still for 1.2 s: a held button stays held")
    for k in 1...4 { check(p.took(states(held), from: ipad, now: 1.48 + Double(k) / 1000).isEmpty, "the states that waited say the same") }
    var t = 1.5
    while t < 2.4 { check(p.tick(now: t).isEmpty, "and none is let go after it"); t += 0.1 }
    check(reports(p.tick(now: 2.5)).count == 1, "silence it listens to for a second counts again")
}
// And when no state was waiting (the device went silent in that very time), the silence is only put off by the time nobody listened: the
// button goes a second later, not many. The last state heard before the clock stood still, then one read as it moved again, before its first tick.
for heard in [0.28, 1.47] {
    var p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    for k in 0...(heard < 0.3 ? 2 : 3) { _ = p.tick(now: Double(k) / 10) }
    _ = p.took(states(PadState(slot: 0, held: [.up])), from: ipad, now: heard)
    if heard < 0.3 { _ = p.tick(now: 0.3) }
    check(p.tick(now: 1.48).isEmpty, "the clock moves again: a button heard at \(heard) stays held")
    var t = 1.5
    while t < 2.4 { check(p.tick(now: t).isEmpty, "heard at \(heard): held at \(t), under a second of silence listened to"); t += 0.1 }
    let e = p.tick(now: 2.5)
    check(reports(e).count == 1 && reports(e)[0].1.isNeutral, "heard at \(heard), then nothing: let go a second after the clock moved again")
}
// A Mac so busy that every look comes late: the time nobody listened was put off whole each time, so a device that went silent kept its
// button held for as long as its connection stood. Ten looks, late or not, are a second of listening.
for gap in [0.55, 0.6, 1.0, 3.0] {
    var p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    _ = p.tick(now: 0)
    _ = p.took(states(PadState(slot: 0, held: [.south])), from: ipad, now: 0)
    var looks = 0, gone = false
    while looks < 100, !gone { looks += 1; gone = reports(p.tick(now: Double(looks) * gap)).first?.1.isNeutral == true }
    check(gone && (9...11).contains(looks), "looks \(gap) s apart, a silent device: let go after ten of them, got \(gone ? "\(looks)" : "never")")
    // The same looks, and a device that goes on saying it: held throughout.
    p = ready()
    _ = p.took(list([0]), from: ipad, now: 0)
    _ = p.tick(now: 0)
    var held = true
    for k in 1...60 {
        _ = p.took(states(PadState(slot: 0, held: [.south])), from: ipad, now: Double(k) * gap - 0.05)
        if !p.tick(now: Double(k) * gap).isEmpty { held = false }
    }
    check(held, "looks \(gap) s apart, a device that says it: held")
}

// MARK: Two windows of one device (Sill's windows each have a connection of their own, and the device's one key)

do {
    let window = ipadAgain
    let both = [ipad: peer("iPad", key: "K1"), window: peer("iPad", key: "K1")]
    var p = ready()
    _ = p.took(list([0], names: ["Touch Controller"]), from: ipad, now: 0)
    _ = p.took(states(PadState(slot: 0, held: [.south])), from: ipad, now: 0.1)
    // A second window opens on the same Mac: its first list has no touch controller, which only a window that shows it has.
    _ = p.update(peers: both, now: 0.2)
    var e = p.took(list([]), from: window, now: 0.2)
    check(e.isEmpty && p.playing.map(\.number) == [1] && p.players[0].state.held == [.south], "a second window without it lets nothing go of the first's: \(e)")
    e = p.took(list([1], names: ["DualSense"]), from: window, now: 0.3)
    check(made(e) == [2] && p.playing.map(\.number) == [1, 2] && p.players[0].state.held == [.south], "a controller of its own beside it: two players, the first's untouched")
    // Gone from the last list that had it: let go and kept, as ever.
    e = p.took(list([]), from: ipad, now: 0.4)
    check(reports(e).map(\.0) == [1] && reports(e)[0].1.isNeutral && removed(e).isEmpty && p.playing.map(\.number) == [2], "off the first's list too: let go and kept")
    // The window that spoke last closes, the other still there with the same controller, at rest and so silent.
    p = ready()
    _ = p.update(peers: both, now: 0)
    _ = p.took(list([0]), from: ipad, now: 0)
    _ = p.took(list([0]), from: window, now: 0.1)
    check(p.players[0].session == window, "the player is the one's that spoke last")
    e = p.update(peers: [ipad: peer("iPad", key: "K1")], now: 1)
    check(e.isEmpty && p.players[0].session == ipad && removed(p.tick(now: 60)).isEmpty, "one window closed: the other's player stays, without a word: \(lines(e))")
    // It closes with a controller that the other does not have: kept as one without a controller, not counted out.
    p = ready()
    _ = p.update(peers: both, now: 0)
    _ = p.took(list([]), from: ipad, now: 0)
    _ = p.took(list([0], names: ["Touch Controller"]), from: window, now: 0.1)
    _ = p.took(states(PadState(slot: 0, held: [.south])), from: window, now: 0.2)
    e = p.update(peers: [ipad: peer("iPad", key: "K1")], now: 1)
    check(reports(e).map(\.0) == [1] && reports(e)[0].1.isNeutral && removed(p.tick(now: 60)).isEmpty && p.players.count == 1 && p.playing.isEmpty,
          "the window with the touch controller closed: let go, and kept while the device is connected: \(lines(e))")
    // Another device's list says nothing of this one's.
    p = ready()
    _ = p.update(peers: [ipad: peer("iPad", key: "K1"), phone: peer("iPhone", key: "K2")], now: 0)
    _ = p.took(list([0]), from: phone, now: 0)
    _ = p.took(list([0]), from: ipad, now: 0)
    check(lines(p.took(list([]), from: ipad, now: 1)).count == 1 && p.playing.map(PadCopy.playerWords) == ["1: iPhone (Xbox Wireless Controller)"], "another device's list keeps none of this one's")
    _ = p.took(list([0]), from: ipad, now: 2)
    e = p.update(peers: [phone: peer("iPhone", key: "K2")], now: 3)
    check(lines(e) == ["Controllers: iPad left; player 2 goes in 10 s."], "nor does its connection take one over: \(lines(e))")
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
        // Three devices (keys), each on one of two connections (a reconnect moves it), or on both: two windows.
        var on: [Int: Int] = [:]   // device → connection index
        var both: Set<Int> = []
        func one(_ d: Int, _ ci: Int) -> ObjectIdentifier { ids[both.contains(d) && Bool.random(using: &rng) ? ci ^ 1 : ci] }
        var paired = [true, true, Bool.random(using: &rng)]
        var live: Set<Int> = []    // made, not removed
        var lastState: [Int: PadState] = [:]
        var now = 0.0
        func push() -> [Effect] {
            var peers: [ObjectIdentifier: Policy.Peer] = [:]
            for (d, ci) in on { for c in both.contains(d) ? [ci, ci ^ 1] : [ci] { peers[ids[c]] = peer("D\(d)", key: "K\(d)", paired: paired[d]) } }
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
            for pl in p.players where lastState[pl.number] != nil {
                // Combined, a player may have another slot than at its last report; a game never sees the slot.
                var last = lastState[pl.number]!
                last.slot = pl.slot
                if last == pl.state { continue }
                check(false, "life \(life): \(what): player \(pl.number)'s last report is not its state"); return false
            }
            return true
        }
        var ok = true
        for _ in 0..<40 where ok {
            now += Double.random(in: 0...1.5, using: &rng)
            let d = Int.random(in: 0..<3, using: &rng)
            switch Int.random(in: 0..<14, using: &rng) {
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
                    ok = judge(p.took(list(slots), from: one(d, ci), now: now), "list")
                }
            case 6, 7, 8:
                if let ci = on[d] {
                    let slots = Array(Set((0..<Int.random(in: 1...2, using: &rng)).map { _ in UInt8.random(in: 0...3, using: &rng) }))
                    let pads = slots.map { PadState(slot: $0, held: PadButtons(rawValue: UInt32.random(in: 0...0xF, using: &rng)),
                                                    tapped: PadButtons(rawValue: UInt32.random(in: 0...0x3, using: &rng)),
                                                    lx: Int16.random(in: -32767...32767, using: &rng)) }
                    ok = judge(p.took(PadStates(seq: 1, pads: pads), from: one(d, ci), now: now), "states")
                }
            case 9:
                mac.lock = [.unlocked, .unlocked, .screenLocked, .offConsole].randomElement(using: &rng)!
                ok = judge(p.update(mac, now: now), "lock")
            case 10:
                if Int.random(in: 0..<5, using: &rng) == 0 { mac.on.toggle(); ok = judge(p.update(mac, now: now), "switch") }
            case 11:
                if both.remove(d) == nil { both.insert(d) }
                ok = judge(push(), "a second window")
            case 12:
                if let ci = on[d] {
                    let used = p.players.contains { $0.key == "K\(d)" && $0.used }, from = one(d, ci)
                    let e = p.took(PadList(pads: Bool.random(using: &rng) ? [PadList.Pad(slot: 0)] : [], combined: true), from: from, now: now)
                    ok = judge(e, "combined")
                    if ok, p.refusal(from) == nil, !e.contains(.rateDropped) {
                        let mine = p.players.filter { $0.key == "K\(d)" }
                        if used, !removed(e).isEmpty { ok = false; check(false, "life \(life): combined in a game: \(removed(e)) disconnect") }
                        if mine.contains(where: { !$0.away && $0.slot != 0 }) || Set(mine.map(\.slot)).count != mine.count {
                            ok = false; check(false, "life \(life): combined, more than one plays: \(mine)")
                        }
                        if let first = mine.min(by: { $0.number < $1.number }), first.slot != 0 { ok = false; check(false, "life \(life): combined, and not the first player: \(mine)") }
                    }
                }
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

/// The input fields of `report` alone, where a descriptor has more than one.
func readDescriptor(_ d: [UInt8], report: Int = 1) -> (fields: [Field], reportBits: Int, reportID: Int?, balanced: Bool) {
    var i = 0, page = 0, usages: [Int] = [], umin = -1, umax = -1, size = 0, count = 0, lmin = 0, lmax = 0, depth = 0, physical = [0, 0], unit = 0
    var fields: [Field] = [], bits = 0, id: Int? = nil, first: Int? = nil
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
        case 0x84: id = u; first = first ?? u
        case 0xA0: depth += 1; usages = []; umin = -1; umax = -1     // a main item: the local items end with it
        case 0xC0: depth -= 1
        case 0x90: usages = []; umin = -1; umax = -1
        case 0x80 where id != nil && id != report: usages = []; umin = -1; umax = -1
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
    return (fields, bits, first, depth == 0)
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
check(PadReports.vendorID == 0x1209 && PadReports.productID == 0x0001, "plain: pid.codes' test IDs")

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

// MARK: The Xbox controller (Noah, 2026-12-23: "Yes, identify as an Xbox controller (called Sill controller)")

let xbox = PadIdentity.xbox
check(PadIdentity.key == "SillControllerIdentity" && PadChoice(setting: nil) == .sills && PadChoice(setting: "nonsense") == .sills && PadChoice(setting: "") == .sills
      && PadChoice.sills.first == .xboxbluetooth, "Sill's own choice unless the key names one: the Xbox controller, its connection asked for again (Noah, 2026-12-25)")
for (word, i) in [("xbox", PadIdentity.xbox), ("xboxboth", .xboxboth), ("xboxbluetooth", .xboxbluetooth), ("playstation", .playstation), ("plain", .plain)] {
    check(PadChoice(setting: word) == .named(i) && PadChoice.named(i).first == i && PadChoice.named(i) != .sills, "the key's \(word) is that one, by hand")
}
check(PadIdentity.allCases.count == 5, "every identity has its row above")
check(PadIdentity.product == "Sill controller", "Noah's words for its name")
check(xbox.vendorID == 0x045E && xbox.productID == 0x0B13 && xbox.version == 0x0517, "the Xbox Wireless Controller's vendor, product and a version of its firmware")
check(PadIdentity.plain.vendorID == 0x1209 && PadIdentity.plain.productID == 0x0001 && PadIdentity.plain.version == 2 && PadIdentity.plain.transport == "Virtual"
      && PadIdentity.plain.descriptor == PadReports.descriptor, "plain: the controller of Sill's own, as it was")
/// The one report of an identity that sends one a state.
extension PadIdentity { func report(for s: PadState) -> [UInt8] { var n: UInt8 = 0; return reports(for: s, last: .neutral(slot: s.slot), quiet: false, count: &n)[0] } }
check(PadIdentity.plain.report(for: PadState(slot: 0, held: [.menu, .up])) == PadReports.report(for: PadState(slot: 0, held: [.menu, .up])), "plain: its own reports")

// macOS 27.3 (AppleGameControllerPersonality.kext): the products it takes from a virtual device (GCIOMatchVirtual), and its reader of
// them (XboxOneHIDServicePlugin), which turns the transport "USB" away.
let macTakesVirtual: [Int: Set<Int>] = [0x045E: [736, 765, 2848, 2835, 2851, 2895, 2818, 2821, 2850, 2876], 0x054C: [3302, 3570, 2508, 1476], 0x057E: [8201]]
for i in PadIdentity.allCases where i != .plain {
    check(macTakesVirtual[i.vendorID]?.contains(i.productID) == true && !(i.vendorID == 0x045E && i.transport == "USB"), "macOS takes \(i.rawValue)'s product from a virtual device")
}
check(xbox.transport.hasPrefix("Bluetooth"), "game libraries read this product's Bluetooth reports only where the transport begins so")

// The descriptor is that controller's own, byte for byte (283 bytes; FNV-1a of the published one).
check(xbox.descriptor.count == 283 && xbox.descriptor.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 } == 0xa4d41abf8089e5e4,
      "the controller's own descriptor")
let xboxDesc = readDescriptor(xbox.descriptor)
check(xboxDesc.balanced && xboxDesc.reportBits == 16 * 8 && XboxReports.reportLength == 17, "report 1: 16 bytes after its ID: \(xboxDesc.reportBits) bits")
func has(_ page: Int, _ usage: Int) -> Bool { xboxDesc.fields.contains { $0.usagePage == page && $0.usages.contains(usage) } }

/// A report as a reader names it: every element an Xbox controller has, the sticks −1…1 with y up, the triggers 0…1.
struct Named: Equatable, CustomStringConvertible {
    var held: Set<String> = [], lx = 0.0, ly = 0.0, rx = 0.0, ry = 0.0, lt = 0.0, rt = 0.0
    var description: String { "\(held.sorted()) \(lx) \(ly) \(rx) \(ry) \(lt) \(rt)" }
}
func u16(_ r: [UInt8], _ i: Int) -> Int { Int(r[i]) | Int(r[i + 1]) << 8 }
func ways(_ hat: Int) -> Set<String> { [1: ["up"], 2: ["up", "right"], 3: ["right"], 4: ["down", "right"], 5: ["down"], 6: ["down", "left"], 7: ["left"], 8: ["up", "left"]][hat] ?? [] }

/// macOS's own reader, as XboxOneHIDServicePlugin does it (read from macOS 27.3's binary): its two layouts told apart by the
/// descriptor's Brake or Accelerator, View among the buttons unless the descriptor has AC Back, Share where it has Record.
func macOS(_ r: [UInt8]) -> Named {
    var n = Named()
    func take(_ on: Bool, _ name: String) { if on { n.held.insert(name) } }
    let a = Int(r[14]), b = Int(r[15]), c = Int(r[16])
    if has(0x02, 0xC5) || has(0x02, 0xC4) {
        take(a & 1 != 0, "A"); take(a & 2 != 0, "B"); take(a & 8 != 0, "X"); take(a & 0x10 != 0, "Y"); take(a & 0x40 != 0, "LB"); take(a & 0x80 != 0, "RB")
        if has(0x0C, 0x224) { take(c & 1 != 0, "View") } else { take(b & 4 != 0, "View"); if has(0x0C, 0xB2) { take(c & 1 != 0, "Share") } }
        take(b & 8 != 0, "Menu"); take(b & 0x10 != 0, "Home"); take(b & 0x20 != 0, "L3"); take(b & 0x40 != 0, "R3")
    } else {
        take(a & 1 != 0, "A"); take(a & 2 != 0, "B"); take(a & 4 != 0, "X"); take(a & 8 != 0, "Y"); take(a & 0x10 != 0, "LB"); take(a & 0x20 != 0, "RB")
        take(a & 0x40 != 0, "View"); take(a & 0x80 != 0, "Menu"); take(b & 1 != 0, "L3"); take(b & 2 != 0, "R3")
    }
    n.held.formUnion(ways(Int(r[13]) & 15))
    func stick(_ i: Int) -> Double { (Double(u16(r, i)) / 65536 - 0.5) * 2 }
    n.lx = stick(1); n.ly = -stick(3); n.rx = stick(5); n.ry = -stick(7)
    n.lt = Double(u16(r, 9)) / 1023; n.rt = Double(u16(r, 11)) / 1023
    return n
}
/// The game library most games and launchers read controllers with, as its driver for this product over Bluetooth does it.
func library(_ r: [UInt8], connection: String = xbox.transport) -> Named {
    var n = Named()
    guard connection.hasPrefix("Bluetooth"), r.count > 16, r[0] == 1 else { return n }
    for (bit, name) in [(0x01, "A"), (0x02, "B"), (0x08, "X"), (0x10, "Y"), (0x40, "LB"), (0x80, "RB")] where Int(r[14]) & bit != 0 { n.held.insert(name) }
    for (bit, name) in [(0x04, "View"), (0x08, "Menu"), (0x10, "Home"), (0x20, "L3"), (0x40, "R3")] where Int(r[15]) & bit != 0 { n.held.insert(name) }
    if r[16] & 1 != 0 { n.held.insert("Share") }
    n.held.formUnion(ways(Int(r[13])))
    func stick(_ i: Int) -> Double { Double(u16(r, i) - 0x8000) / 32768 }
    func trigger(_ i: Int) -> Double { let v = u16(r, i) * 64 - 32768; return Double((v == 32704 ? 32767 : v) + 32768) / 65535 }
    n.lx = stick(1); n.ly = -stick(3); n.rx = stick(5); n.ry = -stick(7); n.lt = trigger(9); n.rt = trigger(11)
    return n
}
/// Every value of the report by its usage, as macOS's HID manager hands them to a reader.
func values(_ r: [UInt8]) -> [(page: Int, usage: Int, value: Int, max: Int, min: Int)] {
    xboxDesc.fields.filter { !$0.constant }.flatMap { f in f.usages.enumerated().map { k, usage in
        (f.usagePage, usage, value(r, bit: f.bitOffset + k * f.size, size: f.size, signed: f.signedMin < 0), f.max, f.signedMin) } }
}
/// A browser that maps this product itself: buttons by usage, Share at the first free place, axes by usage, the triggers
/// (Brake, Accelerator) at the first free ones in the descriptor's order, then its map for the product.
func browser(_ r: [UInt8]) -> Named {
    var n = Named(), buttons: [Int: Bool] = [:], axes: [Int: Double] = [:], late: [Double] = []
    for v in values(r) {
        let share = 2 * Double(v.value - v.min) / Double(v.max - v.min) - 1
        if v.page == 9 { buttons[v.usage - 1] = v.value == 1 } else if v.page == 0x0C { continue }
        else if v.usage - 0x30 < 16 { axes[v.usage - 0x30] = share } else { late.append(share) }
    }
    if let record = values(r).first(where: { $0.page == 0x0C && $0.usage == 0xB2 }) { buttons[(0...).first { buttons[$0] == nil }!] = record.value == 1 }
    for x in late { axes[(0...).first { axes[$0] == nil }!] = x }
    for (i, name) in [(0, "A"), (1, "B"), (3, "X"), (4, "Y"), (6, "LB"), (7, "RB"), (10, "View"), (11, "Menu"), (12, "Home"), (13, "L3"), (14, "R3"), (15, "Share")]
        where buttons[i] == true { n.held.insert(name) }
    let d = axes[9] ?? 9
    if (d >= -1 && d < -0.7) || (d >= 0.95 && d <= 1) { n.held.insert("up") }
    if d >= -0.75 && d < -0.1 { n.held.insert("right") }
    if d >= -0.2 && d < 0.45 { n.held.insert("down") }
    if d >= 0.4 && d <= 1 { n.held.insert("left") }
    n.lx = axes[0] ?? 9; n.ly = -(axes[1] ?? 9); n.rx = axes[2] ?? 9; n.ry = -(axes[5] ?? 9)
    n.lt = ((axes[3] ?? 9) + 1) / 2; n.rt = ((axes[4] ?? 9) + 1) / 2
    return n
}
/// A reader with a published map for the product by place: buttons and axes in the order of their pages and usages.
func mapped(_ r: [UInt8]) -> Named {
    var n = Named()
    let buttons = values(r).filter { $0.page == 9 }.sorted { $0.usage < $1.usage }.map { $0.value == 1 }
    let axes = values(r).filter { $0.page != 9 && $0.page != 0x0C && $0.usage != 0x39 }.sorted { ($0.page, $0.usage) < ($1.page, $1.usage) }.map { 2 * Double($0.value - $0.min) / Double($0.max - $0.min) - 1 }
    guard buttons.count == 15, axes.count == 6, let hat = values(r).first(where: { $0.usage == 0x39 }) else { return n }
    for (i, name) in [(0, "A"), (1, "B"), (3, "X"), (4, "Y"), (6, "LB"), (7, "RB"), (10, "View"), (11, "Menu"), (12, "Home"), (13, "L3"), (14, "R3")] where buttons[i] { n.held.insert(name) }
    if values(r).contains(where: { $0.page == 0x0C && $0.value == 1 }) { n.held.insert("Share") }     // not in the maps; read here so that one list serves
    n.held.formUnion(ways(hat.value))
    n.lx = axes[0]; n.ly = -axes[1]; n.rx = axes[2]; n.ry = -axes[3]; n.rt = (axes[4] + 1) / 2; n.lt = (axes[5] + 1) / 2
    return n
}
let readers: [(String, ([UInt8]) -> Named)] = [("macOS", macOS), ("a game library called Bluetooth", { library($0) }), ("a browser", browser), ("a map by place", mapped)]
func near(_ a: Named, _ b: Named) -> Bool {
    a.held == b.held && zip([a.lx, a.ly, a.rx, a.ry, a.lt, a.rt], [b.lx, b.ly, b.rx, b.ry, b.lt, b.rt]).allSatisfy { abs($0 - $1) < 0.0011 }
}
/// The whole way again (the message, the Mac's rules), then the Xbox report, which every reader has to read as `want`.
func reads(_ s: PadState, _ want: Named, _ what: String, now: Double, line: Int = #line) {
    guard let bytes = PadStates(seq: 1, pads: [s]).encoded(), case .states(let read) = Gamepad.read(bytes) else { return check(false, "\(what): no message", line: line) }
    let states = throughMac.took(read, from: throughSession, now: now).compactMap { if case .report(_, let s) = $0 { return s } else { return nil } }
    check(states.count == 1, "\(what): one report", line: line)
    guard let state = states.last else { return }
    let r = xbox.report(for: state)
    check(r.count == 17 && r[0] == 1, "\(what): report 1, 17 bytes", line: line)
    for (name, reader) in readers { let got = reader(r); check(near(got, want), "\(what), to \(name): \(got), want \(want)", line: line) }
}
check(xbox.report(for: .neutral(slot: 0)) == [1, 0, 0x80, 0, 0x80, 0, 0x80, 0, 0x80, 0, 0, 0, 0, 0, 0, 0, 0], "at rest: the sticks in their middle, everything else 0")
check(xbox.report(for: PadState(slot: 0, lx: -32768, ly: 32767, rx: 32767, ry: -32768, lt: 65535, rt: 65535))[1...12] == [0, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 3, 0xFF, 3],
      "all the way: the sticks' whole range both ways, the triggers' 1023")
clock += 1
for (name, reader) in readers { let n = reader(xbox.report(for: .neutral(slot: 0))); check(near(n, Named()), "at rest, to \(name): \(n)") }
let xboxButtons: [(PadButtons, String)] = [(.south, "A"), (.east, "B"), (.west, "X"), (.north, "Y"), (.leftShoulder, "LB"), (.rightShoulder, "RB"),
                                          (.leftStick, "L3"), (.rightStick, "R3"), (.menu, "Menu"), (.view, "View"), (.home, "Home"), (.share, "Share")]
for (button, name) in xboxButtons {
    clock += 0.01
    reads(PadState(slot: 0, held: button), Named(held: [name]), name, now: clock)
    clock += 0.01
    reads(.neutral(slot: 0), Named(), "\(name) let go", now: clock)
    let said = PadWatch.names.first { $0.0 == button }?.1 ?? ""
    check(said == name || said.hasPrefix(name + " ("), "\(name) in the log: \(said)")
}
for (way, names) in [(.up, ["up"]), ([.up, .right], ["up", "right"]), (.right, ["right"]), ([.down, .right], ["down", "right"]), (.down, ["down"]),
                     ([.down, .left], ["down", "left"]), (.left, ["left"]), ([.up, .left], ["up", "left"])] as [(PadButtons, Set<String>)] {
    clock += 0.01
    reads(PadState(slot: 0, held: way), Named(held: names), "the D-pad \(names.sorted())", now: clock)
}
for step in 1...100 {
    let v = Double(step) / 100
    for (what, state, want) in [("the left stick right", PadState(slot: 0, lx: PadState.axis(v)), Named(lx: v)), ("the left stick left", PadState(slot: 0, lx: PadState.axis(-v)), Named(lx: -v)),
                                ("the left stick up", PadState(slot: 0, ly: PadState.axis(v)), Named(ly: v)), ("the left stick down", PadState(slot: 0, ly: PadState.axis(-v)), Named(ly: -v)),
                                ("the right stick right", PadState(slot: 0, rx: PadState.axis(v)), Named(rx: v)), ("the right stick up", PadState(slot: 0, ry: PadState.axis(v)), Named(ry: v)),
                                ("LT", PadState(slot: 0, lt: PadState.trigger(v)), Named(lt: v)), ("RT", PadState(slot: 0, rt: PadState.trigger(v)), Named(rt: v))] {
        clock += 0.01
        reads(state, want, "\(what) \(v)", now: clock)
    }
}
clock += 0.01
reads(PadState(slot: 0, held: [.leftShoulder, .rightShoulder, .menu, .view, .leftStick, .rightStick, .south, .up], lx: 32767, ry: -32767, lt: 65535, rt: 32768),
      Named(held: ["LB", "RB", "Menu", "View", "L3", "R3", "A", "up"], lx: 1, ry: -1, lt: 1, rt: 0.5), "many at once", now: clock)
// What that controller has no place for changes nothing else, and says so in the log.
for b in [PadButtons.paddle1, .paddle2, .paddle3, .paddle4, .touchpad, .mute] {
    check(xbox.report(for: PadState(slot: 0, held: b)) == xbox.report(for: .neutral(slot: 0)) && xbox.place(b) == nil && PadIdentity.plain.place(b) != nil, "\(b.rawValue): not on an Xbox controller")
}
check(xbox.place(.menu) == "button 12" && xbox.place(.share) == "Record" && PadIdentity.plain.place(.menu) == "button 7", "the places the log says")

// MARK: Steam, and what macOS calls the connection (Noah, 2026-12-24: "The touch controller doesn't seem to be working at all")

/// What macOS says the connection of a controller made by an app is, whatever it was asked for (the IO registry on Noah's Mac,
/// 2026-12-24, 27.3.1). Every reader below goes by this, not by what PadIdentity asks; the readers above passed the evening before because
/// they went by what it asks.
let shown = "Virtual"

/// Steam's reader, as its own library does it: SDL-release-3.4.0-2139-gc53ff74f2 (the libSDL3.dylib in Steam.app, 2026-12-21, read
/// from its code, and the public source of that commit): src/hidapi/mac/hid.c gives a connection that is neither "USB" nor begins with "Bluetooth"
/// no bus; SDL_hidapijoystick.c is_bluetooth = (bus == Bluetooth); SDL_hidapi_xboxone.c UpdateDevice then reads Bluetooth's reports
/// or the cable's packets; SDL_hidapi_ps4.c likewise.
struct Steam {
    let vendor: Int, product: Int, bluetooth: Bool
    /// The versions that pass over the first cable state after they open the controller.
    var dropsFirst = false
    var now: Named? = nil
    /// Packets it made of a report that were not meant as one: read as a state, answered, or kept as a part of a longer one.
    var strayed = 0

    init(_ i: PadIdentity, connection: String, dropsFirst: Bool = false) {
        vendor = i.vendorID; product = i.productID; bluetooth = connection.hasPrefix("Bluetooth"); self.dropsFirst = dropsFirst
    }
    mutating func read(_ r: [UInt8]) {
        if vendor == 0x054C { return dualShock(r) }
        guard vendor == 0x045E else { return }
        if bluetooth { if r[0] == 1, r.count >= 16 { now = library(r, connection: "Bluetooth") } } else { packets(r) }
    }
    private mutating func dualShock(_ r: [UInt8]) {
        guard r[0] == 1, !bluetooth, r.count >= 64, r[31] & 4 == 0 else { return }
        now = sony(r, triggerDigital: true)
    }
    private mutating func packets(_ r: [UInt8]) {
        var at = 0
        while r.count - at > 3 {
            let command = r[at], options = r[at + 1]
            var i = at + 3, length = 0, shift = 0
            func varint(_ i: inout Int) -> Int {
                var v = 0; shift = 0
                for _ in 0..<4 where i < r.count { let b = r[i]; i += 1; v |= Int(b & 0x7F) << shift; shift += 7; if b & 0x80 == 0 { break } }
                return v
            }
            length = varint(&i)
            if options & 0x80 != 0 { _ = varint(&i) }
            if i - at + length > r.count - at { length = max(0, r.count - i) }
            if options & 0xD0 != 0 { strayed += 1 }
            dispatch(command, options, Array(r[min(i, r.count)..<min(i + length, r.count)]), whole: at == 0)
            at = i + length
        }
    }
    private mutating func dispatch(_ command: UInt8, _ options: UInt8, _ p: [UInt8], whole: Bool) {
        if options & 0x0F != 0 { return }
        if !whole { strayed += 1 }
        if options & 0x20 != 0 {
            if command == 7 { var n = now ?? Named(); if p[0] & 1 != 0 { n.held.insert("Home") } else { n.held.remove("Home") }; now = n }
            return
        }
        guard command == 0x20 else { return }
        if dropsFirst { dropsFirst = false; return }
        guard p.count >= 15 else { strayed += 1; return }
        var n = Named()
        if now?.held.contains("Home") == true { n.held.insert("Home") }
        for (bit, name) in [(0x04, "Menu"), (0x08, "View"), (0x10, "A"), (0x20, "B"), (0x40, "X"), (0x80, "Y")] where Int(p[0]) & bit != 0 { n.held.insert(name) }
        for (bit, name) in [(1, "up"), (2, "down"), (4, "left"), (8, "right"), (0x10, "LB"), (0x20, "RB"), (0x40, "L3"), (0x80, "R3")] where Int(p[1]) & bit != 0 { n.held.insert(name) }
        if p.count < 44, p[14] & 1 != 0 { n.held.insert("Share") }
        func trigger(_ i: Int) -> Double { Double(min(65535, u16(p, i) * 64 + (u16(p, i) == 1023 ? 63 : 0))) / 65535 }
        func axis(_ i: Int) -> Double { Double(Int16(bitPattern: UInt16(u16(p, i)))) / 32767 }
        n.lt = trigger(2); n.rt = trigger(4); n.lx = axis(6); n.ly = axis(8); n.rx = axis(10); n.ry = axis(12)
        now = n
    }
}
/// A DualShock 4's report on a cable, as Steam's library and macOS's own reader (DualShock4HIDServicePlugin, 27.3) both take it apart.
func sony(_ r: [UInt8], triggerDigital: Bool) -> Named {
    var n = Named()
    for (bit, name) in [(0x10, "X"), (0x20, "A"), (0x40, "B"), (0x80, "Y")] where Int(r[5]) & bit != 0 { n.held.insert(name) }
    for (bit, name) in [(0x01, "LB"), (0x02, "RB"), (0x10, "View"), (0x20, "Menu"), (0x40, "L3"), (0x80, "R3")] where Int(r[6]) & bit != 0 { n.held.insert(name) }
    if r[7] & 1 != 0 { n.held.insert("Home") }
    if r[7] & 2 != 0 { n.held.insert("Touchpad") }
    n.held.formUnion(ways(Int(r[5] & 15) == 8 ? 0 : Int(r[5] & 15) + 1))
    func stick(_ v: UInt8) -> Double { (Double(v) - 127.5) / 127.5 }
    n.lx = stick(r[1]); n.ly = -stick(r[2]); n.rx = stick(r[3]); n.ry = -stick(r[4])
    // Pressed at 0 is all the way.
    n.lt = triggerDigital && r[8] == 0 && r[6] & 4 != 0 ? 1 : Double(r[8]) / 255
    n.rt = triggerDigital && r[9] == 0 && r[6] & 8 != 0 ? 1 : Double(r[9]) / 255
    return n
}
/// macOS's readers by the product, as it hands on each report: the Xbox one looks at report 1 (2 and 4 are its older firmwares' Home
/// and its battery) and drops every other; the DualShock 4's takes report 1 of 64 bytes unless the connection is "Bluetooth".
func macReads(_ i: PadIdentity, _ all: [[UInt8]]) -> Named? {
    var n: Named?
    for r in all {
        if i.vendorID == 0x045E, r[0] == 1 { n = macOS(r) }
        if i.vendorID == 0x045E, r[0] == 2 || r[0] == 4 { check(false, "\(i.rawValue): macOS would read report \(r[0]) as something else") }
        if i.vendorID == 0x054C, r[0] == 1, shown != "Bluetooth", r.count == 64 { n = sony(r, triggerDigital: false) }
    }
    return n
}
// The failure of 2026-12-24, as it was: macOS reads `xbox`, the default then, Steam nothing at all of it, and all of it were its connection Bluetooth's.
do {
    let press = PadState(slot: 0, held: [.south, .up], lx: 20000)
    var steam = Steam(.xbox, connection: shown), other = Steam(.xbox, connection: "Bluetooth Low Energy"), n: UInt8 = 0
    for r in PadIdentity.xbox.reports(for: press, last: .neutral(slot: 0), quiet: true, count: &n) { steam.read(r); other.read(r) }
    check(steam.now == nil, "xbox, called Virtual: Steam reads nothing (2026-12-24)")
    check(other.now?.held == ["A", "up"], "xbox, called Bluetooth: Steam reads it")
    check(PadIdentity.allCases.filter(\.asksAgain) == [.xboxbluetooth] && PadIdentity.xboxbluetooth.descriptor == xbox.descriptor
          && PadIdentity.xboxbluetooth.report(for: press) == xbox.report(for: press) && PadIdentity.xboxbluetooth.transport == xbox.transport, "xboxbluetooth: the same controller, its connection asked for again")
}
// Sill's own choice and its net: whatever macOS calls the connection after it was asked again, both readers read the controller there is in the end.
for (connection, stays) in [("Bluetooth Low Energy", true), ("Bluetooth", true), ("Virtual", false), ("USB", false), ("", false), ("bluetooth", false), (nil, false)] as [(String?, Bool)] {
    let choice = PadChoice.sills, other = choice.instead(connection: connection), called = connection ?? "nothing"
    check(other == (stays ? nil : .xboxboth), "called \(called): \(stays ? "it stays" : "both ways instead"): \(String(describing: other))")
    // The one made instead was asked for once, so its connection is what macOS calls every such controller.
    let i = other ?? choice.first
    var steam = Steam(i, connection: other == nil ? called : shown), n: UInt8 = 0, last = PadState.neutral(slot: 0)
    for s in [PadState(slot: 0, held: [.south, .up], rx: 32767, lt: 65535), PadState(slot: 0, held: [.home, .menu], ly: -32767), .neutral(slot: 0)] {
        let all = i.reports(for: s, last: last, quiet: true, count: &n)
        last = s
        for r in all { steam.read(r) }
        check(close(steam.now, said(s), 0.0075) && close(macReads(i, all), said(s), 0.0075), "called \(called), \(i.rawValue): Steam \(String(describing: steam.now)), macOS \(String(describing: macReads(i, all))), want \(said(s))")
    }
    check(PadIdentity.allCases.allSatisfy { PadChoice.named($0).instead(connection: connection) == nil }, "called \(called): a word set by hand is obeyed as it is")
}
check(PadCopy.insteadLine(player: 2, connection: "Virtual", form: .xboxboth)
      == "Controllers: macOS calls player 2’s connection Virtual, not Bluetooth, though asked again; made as xboxboth instead, so that Steam reads it too.", "the net's line: which form, and why")
/// The identities whose reports both readers take whatever macOS calls the connection: every state said to both, and read as `want`.
let both: [(PadIdentity, Double)] = [(.xboxboth, 0.0075), (.playstation, 0.0085)]     // the most a stick or trigger is off, each its own steps
func close(_ a: Named?, _ b: Named, _ by: Double) -> Bool {
    guard let a else { return false }
    return a.held == b.held && zip([a.lx, a.ly, a.rx, a.ry, a.lt, a.rt], [b.lx, b.ly, b.rx, b.ry, b.lt, b.rt]).allSatisfy { abs($0 - $1) <= by }
}
func said(_ s: PadState) -> Named {
    var n = Named()
    for (b, name) in [(PadButtons.south, "A"), (.east, "B"), (.west, "X"), (.north, "Y"), (.leftShoulder, "LB"), (.rightShoulder, "RB"), (.leftStick, "L3"),
                      (.rightStick, "R3"), (.menu, "Menu"), (.view, "View"), (.home, "Home"), (.share, "Share"), (.touchpad, "Touchpad")] where s.held.contains(b) { n.held.insert(name) }
    n.held.formUnion(ways(Int(XboxReports.hat(s.held))))
    n.lx = Double(max(-32767, s.lx)) / 32767; n.ly = Double(max(-32767, s.ly)) / 32767
    n.rx = Double(max(-32767, s.rx)) / 32767; n.ry = Double(max(-32767, s.ry)) / 32767
    n.lt = Double(s.lt) / 65535; n.rt = Double(s.rt) / 65535
    return n
}
for (i, by) in both {
    let lacks: Set<String> = i == .playstation ? ["Share"] : ["Touchpad"]
    var steam = Steam(i, connection: shown), count: UInt8 = 250, last = PadState.neutral(slot: 0)
    func say(_ s: PadState, quiet: Bool = false, line: Int = #line) {
        let all = i.reports(for: s, last: last, quiet: quiet, count: &count)
        last = s
        for r in all { steam.read(r) }
        var want = said(s); want.held.subtract(lacks)
        let mac = macReads(i, all)
        check(close(mac, want, by), "\(i.rawValue), to macOS: \(String(describing: mac)), want \(want)", line: line)
        check(close(steam.now, want, by), "\(i.rawValue), to Steam: \(String(describing: steam.now)), want \(want)", line: line)
        for r in all {
            let d = readDescriptor(i.descriptor, report: Int(r[0]))
            check(d.balanced && d.reportBits == (r.count - 1) * 8, "\(i.rawValue): report \(r[0]) as long as the descriptor says: \(d.reportBits) bits", line: line)
        }
    }
    say(.neutral(slot: 0), quiet: true)
    for b in xboxButtons.map(\.0) + [.touchpad] { say(PadState(slot: 0, held: b)); say(.neutral(slot: 0)) }
    for way in [.up, [.up, .right], .right, [.down, .right], .down, [.down, .left], .left, [.up, .left]] as [PadButtons] { say(PadState(slot: 0, held: way)) }
    say(PadState(slot: 0, held: [.up, .down, .left]))
    for step in -100...100 {
        let v = Double(step) / 100
        say(PadState(slot: 0, lx: PadState.axis(v))); say(PadState(slot: 0, ly: PadState.axis(v)))
        say(PadState(slot: 0, rx: PadState.axis(v))); say(PadState(slot: 0, ry: PadState.axis(v)))
        if v >= 0 { say(PadState(slot: 0, lt: PadState.trigger(v))); say(PadState(slot: 0, rt: PadState.trigger(v))) }
    }
    var rng = SystemRandomNumberGenerator()
    for _ in 0..<4000 {
        say(PadState(slot: 0, held: PadButtons(rawValue: UInt32.random(in: 0...0x3FFFF, using: &rng)), lx: .random(in: -32768...32767, using: &rng), ly: .random(in: -32768...32767, using: &rng),
                     rx: .random(in: -32768...32767, using: &rng), ry: .random(in: -32768...32767, using: &rng), lt: .random(in: 0...65535, using: &rng), rt: .random(in: 0...65535, using: &rng)))
    }
    check(steam.strayed == 0, "\(i.rawValue): nothing Steam makes of a report that was not meant for it: \(steam.strayed)")
}
// Every place of the left stick, x and y: the Bluetooth report is one packet that a reader of cable packets passes over, and at rest it is at rest.
do {
    var steam = Steam(.xboxboth, connection: shown), most = 0.0
    for v in stride(from: -32768, through: 32767, by: 1) {
        let r = XboxCableReports.bluetooth(for: PadState(slot: 0, lx: Int16(v), ly: Int16(truncatingIfNeeded: v &* 31)))
        steam.read(r)
        most = max(most, abs(macOS(r).lx - Double(max(-32767, v)) / 32767))
    }
    check(steam.strayed == 0 && steam.now == nil, "every left stick: passed over (\(steam.strayed) strayed)")
    check(most < 0.0075, "and moved by less than 1 %: \(most)")
    let rest = macOS(XboxCableReports.bluetooth(for: .neutral(slot: 0)))
    check(rest.held.isEmpty && abs(rest.lx) < 0.004 && abs(rest.ly) < 0.004 && rest.rx == 0 && rest.ry == 0, "at rest: \(rest)")
    // Without that, the same report is read as something: the check sees what the move is for.
    var plain = Steam(.xboxboth, connection: shown)
    for v in stride(from: -32768, through: 32767, by: 7) { plain.read(XboxReports.report(for: PadState(slot: 0, lx: Int16(v), ly: Int16(truncatingIfNeeded: v &* 31)))) }
    check(plain.strayed > 0, "the report as it is would stray")
}
// A reader that opens the controller while it is at rest and passes over the first state it gets still has the first press.
do {
    var steam = Steam(.xboxboth, connection: shown, dropsFirst: true), n: UInt8 = 255
    for r in PadIdentity.xboxboth.reports(for: PadState(slot: 0, held: .south), last: .neutral(slot: 0), quiet: true, count: &n) { steam.read(r) }
    check(steam.now?.held == ["A"] && n == 2, "the first press after a rest, to a reader that passes over one state; the counter never 0: \(n)")
    n = 0
    let busy = PadIdentity.xboxboth.reports(for: PadState(slot: 0, held: .south), last: .neutral(slot: 0), quiet: false, count: &n)
    check(busy.map { $0[0] } == [1, 0x20] && XboxCableReports.quiet == 0.25, "one of each while states follow each other: \(busy.map { $0[0] })")
    let home = PadIdentity.xboxboth.reports(for: PadState(slot: 0, held: .home), last: .neutral(slot: 0), quiet: false, count: &n)
    check(home.last == [0x07, 0x20, 3, 2, 1, 0x5B], "the Xbox button's own packet: \(home.last ?? [])")
    check(readDescriptor(PadIdentity.xboxboth.descriptor).reportBits == 128 && Array(PadIdentity.xboxboth.descriptor.prefix(282)) == Array(xbox.descriptor.prefix(282)), "the Bluetooth descriptor first, as it was")
}
// The DualShock 4: what it is, and what Steam asks it for as it opens it.
do {
    let ps = PadIdentity.playstation
    check(ps.vendorID == 0x054C && ps.productID == 0x09CC && ps.version == 0x0100 && ps.transport == "USB" && PadIdentity.product == "Sill controller", "a DualShock 4 on a cable")
    let rest = ps.report(for: .neutral(slot: 0))
    check(rest.count == 64 && Array(rest[0...6]) == [1, 128, 128, 128, 128, 8, 0] && rest[7] & 3 == 0 && Array(rest[8...9]) == [0, 0] && rest[31] & 4 == 0, "at rest: \(rest[0...9])")
    check(rest[33] == 1 && rest[35] & 0x80 != 0 && rest[39] & 0x80 != 0, "no finger on its touchpad")
    let full = ps.report(for: PadState(slot: 0, lx: -32768, ly: 32767, rx: 32767, ry: -32768, lt: 65535, rt: 65535))
    check(Array(full[1...4]) == [0, 0, 255, 255] && Array(full[8...9]) == [255, 255] && full[6] & 0x0C == 0x0C, "all the way: \(full[1...9])")
    var n: UInt8 = 0
    let a = ps.reports(for: .neutral(slot: 0), last: .neutral(slot: 0), quiet: false, count: &n)[0], b = ps.reports(for: .neutral(slot: 0), last: .neutral(slot: 0), quiet: false, count: &n)[0]
    check(a[7] >> 2 == 1 && b[7] >> 2 == 2, "its counter goes up")
    let address = ps.feature(0x12, number: 2) ?? [], motion = ps.feature(0x02, number: 2) ?? []
    check(address.count == 16 && address[0] == 0x12 && Array(address[1...6].reversed()) == DualShockReports.address(2), "its address, 16 bytes, the last byte first")
    check(DualShockReports.address(1) != DualShockReports.address(2) && DualShockReports.address(1)[0] & 3 == 2, "each player's its own, of those anybody may make up")
    check(ps.serial(2) == "02:53:69:6c:6c:02" && xbox.serial(2) == "Sill-2", "and its serial number")
    func i16(_ i: Int) -> Int { Int(Int16(bitPattern: UInt16(u16(motion, i)))) }
    check(motion.count == 37 && motion[0] == 2 && [1, 3, 5].allSatisfy { i16($0) == 0 } && [7, 11, 15].allSatisfy { i16($0) == 8640 && i16($0 + 2) == -8640 }
          && i16(19) == 540 && i16(21) == 540 && [23, 27, 31].allSatisfy { i16($0) == 8192 && i16($0 + 2) == -8192 }, "how its sensors are set, 37 bytes")
    check(ps.feature(0xA3, number: 1) == nil && PadIdentity.allCases.allSatisfy { $0 == ps || $0.feature(0x12, number: 1) == nil }, "nothing else, and none of another controller")
    check(ps.place(.south) == "button 2" && ps.place(.view) == "button 9" && ps.place(.share) == nil && ps.hat([.up]) == 0, "the places the log says")
}

// MARK: A person's press (FullScreenPick.Handover)
do {
    func press(_ to: PadState, _ from: PadState = .neutral(slot: 0)) -> Bool { GamepadHostPolicy.presses(to, after: from) }
    let a = PadState(slot: 0, held: [.south])
    check(press(a) && press(PadState(slot: 0, held: [.up])), "a button or the D-pad down: a press")
    check(!press(a, a) && !press(.neutral(slot: 0), a), "held on, or let go: none")
    check(press(PadState(slot: 0, held: [.south, .east]), a), "a second button beside it: a press")
    check(!press(PadState(slot: 0, lx: 32767, ry: -32767)), "a stick: none")
    check(press(PadState(slot: 0, lt: 40000)) && press(PadState(slot: 0, rt: 40000)) && !press(PadState(slot: 0, rt: 65535), PadState(slot: 0, rt: 40000))
          && !press(PadState(slot: 0, lt: Gamepad.triggerHeld)), "a trigger past 5 %: a press, once")
}

// MARK: PadWatch: each element in the log as it changes
do {
    var w = PadWatch()
    let me = "Controllers: player 1: "
    func lines(_ s: PadState, _ now: Double) -> [String] { w.lines(1, s, as: .xbox, now: now) }
    check(PadWatch.key == "SillControllerLog" && !UserDefaults(suiteName: "gamepad-host-check-\(getpid())")!.bool(forKey: PadWatch.key), "off unless set")
    check(lines(.neutral(slot: 0), 0) == [], "at rest: nothing")
    check(lines(PadState(slot: 0, held: [.leftShoulder]), 1) == [me + "LB down (button 7)"], "LB down")
    check(lines(PadState(slot: 0, held: [.leftShoulder, .menu]), 1.5) == [me + "Menu (Start) down (button 12)"], "Menu down beside it")
    check(lines(PadState(slot: 0, held: [.menu]), 2.25) == [me + "LB up after 1.25 s (button 7)"], "LB up, how long it was held")
    check(lines(PadState(slot: 0), 2.5) == [me + "Menu (Start) up after 1.00 s (button 12)"], "Menu up")
    check(lines(PadState(slot: 0, held: [.up]), 3) == [me + "D-pad up (hat 1)"], "the D-pad")
    check(lines(PadState(slot: 0, held: [.up, .right]), 4) == [me + "D-pad up right (hat 2)"], "slid")
    check(lines(PadState(slot: 0), 5) == [me + "D-pad let go after 2.00 s"], "let go, held since the first direction")
    check(lines(PadState(slot: 0, lx: 13762, ly: -3277), 6) == [me + "left stick 0.42 −0.10 · right stick 0.00 0.00 · LT 0.00 RT 0.00"], "a stick")
    check(lines(PadState(slot: 0, lx: 20000), 6.1) == [], "at most every quarter of a second")
    check(lines(PadState(slot: 0, lx: 32767), 6.3) == [me + "left stick 1.00 0.00 · right stick 0.00 0.00 · LT 0.00 RT 0.00"], "then the newest")
    let rest = me + "left stick 0.00 0.00 · right stick 0.00 0.00 · LT 0.00 RT 0.00"
    check(lines(PadState(slot: 0), 6.35) == [rest], "coming to rest at once")
    // A trigger pulled and let go within the quarter second the values wait: both its lines, with the furthest it went.
    check(lines(PadState(slot: 0, rt: 13107), 6.4) == [me + "RT down"], "RT down at once")
    check(lines(PadState(slot: 0, rt: 65535), 6.45) == [], "further")
    check(lines(PadState(slot: 0, rt: 6000), 6.5) == [], "still down")
    check(lines(PadState(slot: 0), 6.55) == [me + "RT up after 0.15 s, as far as 1.00"], "RT up, as far as it went")
    check(lines(PadState(slot: 0, lt: 32768), 7) == [me + "LT down", me + "left stick 0.00 0.00 · right stick 0.00 0.00 · LT 0.50 RT 0.00"], "LT half way, its value")
    check(lines(PadState(slot: 0), 8) == [me + "LT up after 1.00 s, as far as 0.50", rest], "LT up")
    check(lines(PadState(slot: 0, lt: 3000), 9) == [me + "left stick 0.00 0.00 · right stick 0.00 0.00 · LT 0.05 RT 0.00"], "under a twentieth: a value, not a press")
    check(lines(PadState(slot: 0), 9.1) == [rest], "and at rest")
    check(lines(PadState(slot: 0, held: [.paddle1]), 10) == [me + "P1 down (not on this controller)"], "a paddle: that controller has none")
    check(w.lines(2, PadState(slot: 1, held: [.leftStick, .up]), as: .plain, now: 7) == ["Controllers: player 2: L3 down (button 8)", "Controllers: player 2: D-pad up (hat 0)"],
          "another player on its own, the plain controller's places")
    w.forget(2)
    check(w.lines(2, PadState(slot: 1), as: .plain, now: 8) == [], "a player gone is forgotten")
}

print(failures == 0 ? "gamepad-host: all \(checks) checks passed" : "gamepad-host: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
