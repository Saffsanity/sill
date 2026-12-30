// ThumbnailsRest (Sources/SillHost/ThumbnailsRest.swift): no thumbnails while every device's person has left Sill. Found by
// reading on 2026-12-30: the Mac took every window's picture for a device that showed none. Tests/checks/thumbnails-rest/run.sh
// compiles it.
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failed += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}
func rest(_ connected: [Int], _ away: Set<Int>) -> Bool { ThumbnailsRest.rest(connected: connected, lookingAway: away) }

check(rest([1], [1]), "the one device looks away: none is taken")
check(!rest([1], []), "it looks: they are")
check(!rest([1, 2], [1]) && !rest([1, 2], [2]), "one of two looks: they are, for it")
check(rest([1, 2], [1, 2]), "both look away: none")
check(!rest([], []) && !rest([], [1]), "no device: not this rule's (the catalog does not look at all)")
check(!rest([1], [2]), "one that left does not count for one that is there")

// MARK: Random lives, over the catalog's passes (one every 2 s; a still window's thumbnail is due after 6)

var seed: UInt64 = 20261230
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
var wrongly = 0, missed = 0, taken = 0, without = 0
for _ in 0..<20_000 {
    var connected: [Int] = [], away: Set<Int> = [], next = 1, stamp: Int?, stampWithout: Int?
    for t in stride(from: 0, to: 60, by: 2) {
        switch random(6) {
        case 0 where connected.count < 4: connected.append(next); next += 1; stamp = nil; stampWithout = nil     // a new one needs them all
        case 1 where !connected.isEmpty: let id = connected.remove(at: random(connected.count)); away.remove(id)
        case 2, 3: if let id = connected.randomElement(using: &generator) { away.insert(id) }
        case 4: if let id = connected.randomElement(using: &generator) { away.remove(id) }
        default: break
        }
        guard !connected.isEmpty else { continue }
        let looks = connected.contains { !away.contains($0) }
        if stampWithout.map({ t - $0 >= 6 }) ?? true { without += 1; stampWithout = t }
        if !rest(connected, away) {
            if !looks { wrongly += 1 }
            if stamp.map({ t - $0 >= 6 }) ?? true { taken += 1; stamp = t }
        } else if looks { missed += 1 }
    }
}
struct Seeded: RandomNumberGenerator { mutating func next() -> UInt64 { UInt64(random(1 << 30)) << 34 ^ UInt64(random(1 << 30)) << 4 } }
var generator: Seeded { get { Seeded() } set {} }
check(wrongly == 0, "20,000 random lives: no pass takes them while all look away (\(wrongly))")
check(missed == 0, "...and none is left out while one looks (\(missed))")
check(taken < without, "...\(taken) passes that take them, \(without) without the rule")

// MARK: Its use

func text(_ file: String) -> String { (try? String(contentsOfFile: "Sources/SillHost/" + file, encoding: .utf8)) ?? "" }
let arguments = CommandLine.arguments
let catalog = arguments.count > 1 ? (try? String(contentsOfFile: arguments[1], encoding: .utf8)) ?? "" : text("WindowCatalog.swift")
let host = arguments.count > 2 ? (try? String(contentsOfFile: arguments[2], encoding: .utf8)) ?? "" : text("StreamCoordinator.swift")
check(catalog.contains("private func refreshThumbnails() async {\n        guard !Self.screenless else { return }      // TEST ONLY: no captures either\n        guard !thumbnailsRest() else { return }"),
      "asked at each pass, before any is taken")
check(catalog.contains("func thumbnailsLookedAtAgain() { lookNow() }"), "one that looks again gets a pass at once")
check(host.contains("ThumbnailsRest.rest(connected: $0.connections.keys, lookingAway: $0.unwatched)"), "by the devices there are, and those that said they look away")
check(host.contains("                    self.unwatched.remove(id)\n                    self.catalog.thumbnailsLookedAtAgain()\n"), "...the pass once it no longer counts as looking away")

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
