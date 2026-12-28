import Foundation

// DisplayNumbers (Sources/SillHost/DisplayNumbers.swift): the number macOS gives each display, and Sill's display with
// another one's (issue #357: every picked window black until the Mac restarted). Over a model of how macOS gives the
// numbers out, as measured on Noah's Mac and in the public reports the file's header names: the Mac's own ports have the
// first ones, and a virtual display (Sill's, a DisplayLink dock's monitors, Sidecar) gets `ports` plus how many virtual
// ones are there as it comes, whichever numbers are free.

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; print("FAIL \(what())") }
}
typealias N = DisplayNumbers
typealias D = N.Display

struct Mac {
    var ports: UInt32 = 3
    var online: [D] = []
    var virtual: Set<UInt32> = []
    var next: UInt32 = 1
    /// A monitor on the Mac's own port number `port`, or its own screen (0).
    mutating func plug(_ name: String, port: UInt32) -> UInt32 {
        online.append(D(id: next, number: port, what: .screen, name: name))
        next += 1
        return next - 1
    }
    mutating func come(_ name: String?, _ what: N.What) -> UInt32 {
        online.append(D(id: next, number: ports + UInt32(virtual.count), what: what, name: name))
        virtual.insert(next)
        next += 1
        return next - 1
    }
    mutating func go(_ id: UInt32) { online.removeAll { $0.id == id }; virtual.remove(id) }
    func number(_ id: UInt32) -> UInt32 { online.first { $0.id == id }!.number }
    func sharing(_ id: UInt32) -> D? { N.sharing(id, in: online) }

    /// Sill's display as SillDisplays makes it (`make`, then `waitUntilUp`): one, and one more beside those before while it
    /// shares a number, which then go. Its ID and how many were made; nil when none got a number of its own.
    mutating func makeSills() -> (id: UInt32?, made: Int) {
        var sharers: [UInt32] = []
        while true {
            let id = come(nil, .sills)
            guard sharing(id) != nil else {
                for s in sharers { go(s) }
                return (id, sharers.count + 1)
            }
            guard N.again(after: sharers.count + 1) else {
                for s in sharers + [id] { go(s) }
                return (nil, sharers.count + 1)
            }
            sharers.append(id)
        }
    }
}

// MARK: The night of 2026-11-12 (Sill.log and macOS's own; the closed MacBook's screen has port 0)

var night = Mac()
let desktop = night.come(nil, .sills)                                   // 01:11:55: Sill's display for a Mac with no screen
let dell = night.come("DELL P2219H", .screen), len = night.come("LEN P24q-20", .screen)      // 01:11:58: the dock's monitors
check([night.number(desktop), night.number(dell), night.number(len)] == [3, 4, 5], "3, 4 and 5")
let beside = night.come(nil, .sills)                                    // 01:12:24: five picks beside it
check(night.number(beside) == 6 && night.sharing(beside) == nil, "the picks beside it: 6, its own")
night.go(beside)
night.go(desktop)                                                       // 01:18:59: the iPad leaves
var black = night
let pick = black.come(nil, .sills)                                      // 02:22:43 on: every pick
check(black.number(pick) == 5 && black.sharing(pick)?.name == "LEN P24q-20", "every pick then: the main monitor's 5, whose 75 Hz the black stream ran at")
check(black.sharing(len)?.id == pick, "and the monitor shares it too")
// What Sill does now.
var now = night
let (own, made) = now.makeSills()
check(made == 2 && own.map { now.number($0) == 6 && now.sharing($0) == nil } == true, "made once more beside itself: 6, its own")
check(now.online.count == 3, "and the one that shared has gone")
check(N.sharing(dell, in: now.online) == nil && N.sharing(len, in: now.online) == nil, "each monitor has its own again")
// What did not make it happen that night: the monitors there first, a restart.
var restarted = Mac()
_ = restarted.come("DELL P2219H", .screen); _ = restarted.come("LEN P24q-20", .screen)
for _ in 0..<5 {
    let (id, made) = restarted.makeSills()
    check(made == 1 && id.map { restarted.number($0) == 5 } == true, "the monitors first: 5 each time, one make")
    restarted.go(id!)
}

// MARK: How it comes back: the dock unplugged and plugged in while a window streams (0.7.0)

var dock = Mac()
_ = dock.plug("Built-in Retina Display", port: 0)
var d1 = dock.come("DELL P2219H", .screen), d2 = dock.come("LEN P24q-20", .screen)
var streams = dock.makeSills().id!
check(dock.number(streams) == 5, "a window streams from 5")
dock.go(d1); dock.go(d2)
check(dock.sharing(streams) == nil, "the dock out: it streams on")
d1 = dock.come("DELL P2219H", .screen); d2 = dock.come("LEN P24q-20", .screen)
check(dock.sharing(streams)?.name == "LEN P24q-20", "the dock in again: the second monitor has its number")
var old070 = dock
old070.go(streams)
for _ in 0..<3 {
    let next = old070.come(nil, .sills)
    check(old070.sharing(next) != nil, "0.7.0: every pick from then on shares it")
    old070.go(next)
}
dock.go(streams)                                                        // Sill makes its display again (`lookAtNumbers`, then `makeSills`)
var again = dock.makeSills()
check(again.made == 2 && dock.sharing(again.id!) == nil && dock.number(again.id!) == 6, "Sill's made again: a number of its own")
// The one made apart is out of the way of the same dock the next time.
dock.go(d1); dock.go(d2)
d1 = dock.come("DELL P2219H", .screen); d2 = dock.come("LEN P24q-20", .screen)
check(dock.sharing(again.id!) == nil, "out and in once more: nothing shares")

// MARK: Both of Sill's displays there as the dock comes: two numbers taken, a third make

var both = Mac()
_ = both.come("A", .screen); _ = both.come("B", .screen)
let vd = both.makeSills().id!, window = both.makeSills().id!
check([both.number(vd), both.number(window)] == [5, 6], "the Virtual Desktop and a window's display: 5 and 6")
for d in both.online where d.what == .screen { both.go(d.id) }
_ = both.come("A", .screen); _ = both.come("B", .screen)
check(both.sharing(vd)?.name == "A" && both.sharing(window)?.name == "B", "the dock in again: a monitor on each of Sill's")
both.go(vd); both.go(window)
again = both.makeSills()
check(again.made == 3 && both.sharing(again.id!) == nil && both.number(again.id!) == 7, "with both gone: 5 and 6 taken, the third has its own")

// MARK: A window's display with the Virtual Desktop's number for a moment (Noah's Mac, 2026-12-26 02:34:50)

// A display older than the Virtual Desktop goes (there, the one it had taken the place of as Color changed; as well a dock's
// monitor), and the next one of Sill's, a window's, gets the Virtual Desktop's number until one more is made beside it. macOS read
// no mode of the Virtual Desktop from then on (SillDisplays.unread looks for it).
var victim = Mac()
_ = victim.plug("Built-in Retina Display", port: 0)
let before = victim.come(nil, .sills)
let desk = victim.come(nil, .sills)
victim.go(before)
check(victim.number(desk) == 4 && victim.sharing(desk) == nil, "alone with a number that goes by two: 4")
let first = victim.come(nil, .sills)
check(victim.sharing(first)?.id == desk && victim.sharing(desk)?.what == .sills, "the next window's display: the Virtual Desktop's 4, for the moment until one more is up")
victim.go(first)
let (its, twice) = victim.makeSills()
check(twice == 2 && its.map { victim.number($0) == 5 } == true && victim.sharing(desk) == nil, "one more beside it: 5, its own, as Sill.log says it")

// MARK: Never without cause: a monitor on the Mac's own ports, and the displays it does not count

var real = Mac(ports: 5)
for port in 0..<5 { _ = real.plug("port \(port)", port: UInt32(port)) }
for n in 0..<3 {
    let (id, made) = real.makeSills()
    check(made == 1 && id.map { real.number($0) == 5 + UInt32(n) } == true, "every port in use, \(n) of Sill's there: one make")
}
let one = D(id: 1, number: 3, what: .screen, name: "one"), standIn = D(id: 2, number: 3, what: .standIn, name: nil)
check(N.sharing(1, in: [one, standIn]) == nil, "macOS's stand-in, which goes by itself: no one's number")
check(N.sharing(2, in: [one, standIn])?.id == 1, "…though it shares ours")
check(N.sharing(9, in: [one]) == nil && N.sharing(1, in: [one]) == nil, "a display that is not there, or alone")
let unread = [D(id: 1, number: N.none, what: .sills, name: nil), D(id: 2, number: N.none, what: .screen, name: "x")]
check(N.sharing(1, in: unread) == nil, "two with no number yet share none")
check(N.sharing(1, in: [D(id: 1, number: 4, what: .sills, name: nil), D(id: 2, number: 4, what: .sills, name: nil)])?.id == 2,
      "another display of Sill's (the Virtual Desktop, another account's Sill) counts")

// MARK: Random docks, windows and Virtual Desktops

var rng = SystemRandomNumberGenerator()
var clashes = 0, thirds = 0, gaveUp = 0, makesInAll = 0
for _ in 0..<4_000 {
    var mac = Mac(ports: [3, 5].randomElement()!)
    if Bool.random() { _ = mac.plug("built-in", port: 0) }
    if Bool.random() { _ = mac.plug("HDMI", port: 1) }
    var monitors: [UInt32] = [], sills: [UInt32?] = [nil, nil]          // a dock's monitors; the window's and the Desktop's
    for _ in 0..<40 {
        switch Int.random(in: 0...5) {
        case 0 where monitors.count < 2: monitors.append(mac.come("dock \(monitors.count)", .screen))
        case 1: for m in monitors { mac.go(m) }; monitors = []
        case 2, 3:
            let role = Int.random(in: 0...1)
            // A display that shares is made again, as the stage's reuse and the look at the numbers have it.
            if let id = sills[role], mac.sharing(id) == nil { continue }
            if let id = sills[role] { mac.go(id); clashes += 1 }
            let (id, made) = mac.makeSills()
            makesInAll += 1
            if made == 3 { thirds += 1 }
            if id == nil { gaveUp += 1 }
            sills[role] = id
            check(id.map { mac.sharing($0) == nil } ?? true, "a display Sill keeps has a number of its own")
            check(mac.online.filter { $0.what == .sills }.count == sills.compactMap { $0 }.count, "and nothing else of Sill's stays")
        default:
            let role = Int.random(in: 0...1)
            if let id = sills[role] { mac.go(id); sills[role] = nil }
        }
    }
}
check(clashes > 100 && thirds > 20, "the random docks came to clashes (\(clashes)) and third makes (\(thirds))")
check(gaveUp * 200 < makesInAll, "hardly any without a number of its own after \(N.makes) (\(gaveUp) of \(makesInAll))")
check(N.makes == 3 && N.again(after: 1) && N.again(after: 2) && !N.again(after: 3), "three at most")
check(N.tries(gaveUpBeside: nil, others: [1, 2]) && !N.tries(gaveUpBeside: [1, 2], others: [2, 1]) && N.tries(gaveUpBeside: [1, 2], others: [1, 3]),
      "given up beside these displays: tried again only once they changed")
check(N.settles == 2, "two quiet seconds")

// MARK: The lines

check(N.numbersLine(now.online) == "Displays: numbers 4 “DELL P2219H”, 5 “LEN P24q-20”, 6 Sill's.", "the numbers' line: \(N.numbersLine(now.online) ?? "nil")")
check(N.numbersLine(night.online) == nil, "none without a display of Sill's")
check(N.numbersLine([D(id: 7, number: 3, what: .screen, name: nil), D(id: 8, number: N.none, what: .sills, name: nil), D(id: 9, number: 0, what: .standIn, name: nil)])
      == "Displays: numbers 0 macOS's stand-in, 3 display 7, none Sill's.", "a screen with no name, a display with no number, the stand-in")
let lenovo = D(id: 126, number: 5, what: .screen, name: "LEN P24q-20")
check(N.sharedLine(mine: 129, other: lenovo).hasPrefix("Displays: macOS gave Sill's display 129 the number of “LEN P24q-20” (5), and"), "the shared line")
check(N.sharedLine(mine: 129, other: D(id: 1, number: 5, what: .sills, name: nil)).contains("the number of another display of Sill's (5)"), "…with one of Sill's own")
check(N.ownLine(mine: 130, number: 6) == "Displays: Sill's display is 130 now, with a number of its own (6).", "the own line")
check(N.gaveUpLine(other: lenovo, made: 3).contains("“LEN P24q-20” (5) after 3 tries.") && N.gaveUpLine(other: lenovo, made: 1).contains("after 1 try."), "the line that gives up")
check(N.cameLine(mine: 129, other: lenovo).hasPrefix("Displays: “LEN P24q-20” came with the number of Sill's display 129 (5)"), "the line for one that came later")
check(!N.summary.isEmpty && N.summary.count < 45, "the menu's words are few")

print("display-numbers: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
