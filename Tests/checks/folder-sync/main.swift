import Foundation
import CryptoKit

// The Sill Folder (docs/files-sync-plan.md), against Sources/StreamProtocol and FileStore compiled into this binary as
// one module (module.txt): the wire's ops and fields, additive; SyncNames on hostile names; the index; SyncPlanner case
// by case, then its properties on 20,000 random three-way states applied through a model of both folders; SyncPolicy;
// the words; SyncDisk and FileStore.finishSync on a scratch folder (links, folders, hidden files, a file changed under a
// step, a move into place, names that try to leave the folder).
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: @autoclosure () -> String, line: Int = #line) {
    check(a == b, "\(what()): got \(a), expected \(b)", line: line)
}
let sorted = JSONEncoder(); sorted.outputFormatting = .sortedKeys
func json<T: Encodable>(_ x: T) -> String { String(decoding: try! sorted.encode(x), as: UTF8.self) }
func sha(_ d: Data) -> String { Base64URL.encode(Data(SHA256.hash(data: d))) }
func h(_ s: String) -> String { sha(Data(s.utf8)) }
func e(_ name: String, _ content: String) -> SyncEntry { SyncEntry(name: name, size: UInt64(content.utf8.count), sha256: h(content)) }
struct RNG {
    var x: UInt64
    mutating func next() -> UInt64 { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return x }
    mutating func int(_ n: Int) -> Int { n <= 1 ? 0 : Int(next() % UInt64(n)) }
    mutating func chance(_ p: Double) -> Bool { Double(next() % 1_000_000) / 1_000_000 < p }
}
extension RNG: RandomNumberGenerator {}
typealias Plan = SyncPlanner

// MARK: - The wire

eq(FileOp.syncList.rawValue, "syncList", "the listing's op"); eq(FileOp.syncPlan.rawValue, "syncPlan", "the plan's op")
eq(FileOp.syncAsk.rawValue, "syncAsk", "the ask's op")
for op in [FileOp.syncList, .syncPlan, .syncAsk] {
    let t = FileTransfer(op: op.rawValue)
    check(FileTransfer.parse(t.payload ?? Data())?.knownOp == op, "\(op) round-trips")
}
eq(json(FileTransfer.syncList(folder: "T", entries: [e("a.txt", "a")], skipped: 2)),
   #"{"entries":[{"name":"a.txt","sha256":"\#(h("a"))","size":1}],"folder":"T","op":"syncList","skipped":2}"#, "a listing")
eq(json(FileTransfer.syncPlan(steps: [SyncStep(.rename, "a", to: "b", sha256: "S"), SyncStep(.send, "c", sha256: "T")], skipped: 0)),
   #"{"op":"syncPlan","skipped":0,"steps":[{"name":"a","op":"rename","sha256":"S","to":"b"},{"name":"c","op":"send","sha256":"T"}]}"#, "a plan")
eq(json(FileTransfer.syncRefused(.locked)), #"{"op":"syncPlan","reason":"locked"}"#, "a refused listing: a plan with its reason alone")
eq(json(FileTransfer.syncAsk), #"{"op":"syncAsk"}"#, "an ask")
eq(json(FileTransfer.syncList(folder: "T", entries: [], skipped: 1, held: ["big.mov"])),
   #"{"entries":[],"folder":"T","held":["big.mov"],"op":"syncList","skipped":1}"#, "a listing with a file held back")
eq(json(FileTransfer.syncPlan(steps: [], skipped: 0, unreadable: 2)), #"{"op":"syncPlan","skipped":0,"steps":[],"unreadable":2}"#,
   "a plan with the Mac's unreadable files counted")
check(!json(FileTransfer.syncPlan(steps: [], skipped: 0)).contains("unreadable"), "none unreadable: the key left out")
check(Wire.decode(FileTransfer.self, from: Data(#"{"op":"syncList","folder":"T","entries":[],"skipped":0}"#.utf8))?.held == nil,
      "a listing without it: nothing held")
let so = FileTransfer.syncOffer(transfer: 9, files: [FileTransfer.File(id: 1, name: "a", size: 1, sha256: "S", base: "")])
eq(json(so), #"{"files":[{"base":"","id":1,"name":"a","sha256":"S","size":1}],"op":"offer","sync":true,"transfer":9}"#, "a sync offer")
check(!json(FileTransfer.offer(transfer: 9, files: [FileTransfer.File(id: 1, name: "a", size: 1)])).contains("sync")
      && !json(FileTransfer.offer(transfer: 9, files: [FileTransfer.File(id: 1, name: "a", size: 1)])).contains("base"),
      "an ordinary offer says nothing of sync, sha256 or base")
check(FilePolicy.offer(so) != nil, "a sync offer reads as an offer")
struct OlderOffer: Decodable { var op: String; var transfer: UInt32; var files: [OlderFile] }
struct OlderFile: Decodable { var id: UInt32; var name: String; var size: UInt64 }
check(Wire.decode(OlderOffer.self, from: so.payload ?? Data())?.files.first?.name == "a", "an older reader of an offer skips the new fields")
let laterStep = Wire.decode(SyncStep.self, from: Data(#"{"op":"copy","name":"a","sha256":"S"}"#.utf8))
check(laterStep != nil && laterStep?.knownOp == nil, "a step from a later build decodes and is not known (skipped)")
var hello = Hello(appVersion: "0.8.0", files: 1)
check(!json(hello).contains("sync"), "a hello without it leaves the key out")
hello.sync = SyncPolicy.generation
check(json(hello).contains(#""sync":1"#) && Wire.decode(Hello.self, from: Wire.encode(hello))?.sync == 1, "the hello's sync: 1, read back")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.7.0","files":1}"#.utf8))?.sync == nil, "an older device's hello: sync nil")
var list = WindowList(macName: "Mac", windows: [], active: .desktop, launchID: "L", hostVersion: "0.8.0", protocol: 1)
check(!json(list).contains("sync"), "a list without it leaves the key out")
list.sync = 1
check(json(list).contains(#""sync":1"#) && Wire.decode(WindowList.self, from: Wire.encode(list))?.sync == 1, "the list's sync: 1, read back")
eq(SyncPolicy.listValue(identity: false, on: true), nil, "no identity (the CLI's plain door): left out")
eq(SyncPolicy.listValue(identity: true, on: false), 0, "the switch off: 0")
eq(SyncPolicy.listValue(identity: true, on: true), 1, "on: 1")
let bigList = FileTransfer.syncList(folder: UUID().uuidString, entries: (0..<SyncPolicy.maxEntries).map {
    SyncEntry(name: FileNames.clean(String(repeating: "あ", count: 66) + "\($0)"), size: SyncPolicy.maxFileBytes, sha256: h("\($0)"))
}, skipped: 0)
check((bigList.payload?.count ?? .max) < FileTransfer.maxPayload, "1,000 entries with the longest names fit under the cap (\(bigList.payload?.count ?? -1) bytes)")

// MARK: - Names

for bad in ["", ".", "..", "../x", "a/b", "/etc/passwd", "a\u{0}b", ".hidden", "a:b", "x\u{202E}txt", "name.", "name ", " name",
            "a\nb", "Icon\r", "zero\u{200B}width", String(repeating: "a", count: 201), "..\\x", ".."] {
    check(!SyncNames.valid(bad), "not a name the folder takes: \(bad.debugDescription)")
}
for good in ["Notes.txt", "a", "é.txt", "e\u{301}.txt", "Résumé (final).pdf", "あいう.png", String(repeating: "a", count: 200), "a..b", "back\\slash"] {
    check(SyncNames.valid(good), "a name the folder takes: \(good.debugDescription)")
}
eq(SyncNames.key("A.TXT"), SyncNames.key("a.txt"), "case: one key")
eq(Array(SyncNames.key("e\u{301}.txt").unicodeScalars), Array(SyncNames.key("é.txt").unicodeScalars), "NFD and NFC: one key, the same scalars (the index's JSON)")
check(SyncNames.key("a.txt") != SyncNames.key("b.txt"), "two names, two keys")
check(SyncNames.validHash(h("x")) && !SyncNames.validHash("short") && !SyncNames.validHash(h("x") + "A")
      && !SyncNames.validHash(String(h("x").dropLast()) + "="), "a hash is 43 base64url characters")
check(SyncNames.validToken(UUID().uuidString) && !SyncNames.validToken("short") && !SyncNames.validToken("../../" + UUID().uuidString)
      && !SyncNames.validToken(String(repeating: "a", count: 65)), "a folder's token: 16 to 64 letters, digits and hyphens")
eq(SyncNames.conflict("Notes.txt", device: "iPhone", taken: { _ in false }), "Notes (iPhone).txt", "a conflict's name")
eq(SyncNames.conflict("Notes.txt", device: "iPhone", taken: { $0 == SyncNames.key("Notes (iPhone).txt") }), "Notes (iPhone 2).txt", "taken: the next")
eq(SyncNames.conflict("README", device: "iPad", taken: { _ in false }), "README (iPad)", "no extension")
eq(SyncNames.conflict("a.txt", device: "Noah’s/iPhone:\u{202E}", taken: { _ in false }), "a (Noah’s-iPhone-).txt", "a device name made a name's part")
eq(SyncNames.conflict("a.txt", device: "", taken: { _ in false }), "a (device).txt", "no device name")
eq(SyncNames.conflict("a.txt", device: "iPhone", taken: { _ in true }), nil, "every try taken: none")
let longName = String(repeating: "b", count: 195) + ".txt"
let longConflict = SyncNames.conflict(longName, device: "iPhone", taken: { $0 == SyncNames.key(longName) })
check(longConflict.map { SyncNames.valid($0) && SyncNames.key($0) != SyncNames.key(longName) } == true, "a long name's conflict is a valid other name")

// MARK: - The index

var idx = SyncIndex(macFolder: "M", deviceFolder: "D", base: ["a": h("a")])
idx.adopt(mac: "M", device: "D"); eq(idx.base, ["a": h("a")], "the same folders keep what was agreed")
idx.adopt(mac: "M", device: "D2"); eq(idx.base, [:], "the device's folder made anew: forgotten"); eq(idx.deviceFolder, "D2", "its new token kept")
idx = SyncIndex(macFolder: "M", deviceFolder: "D", base: ["a": h("a")]); idx.adopt(mac: "M2", device: "D"); eq(idx.base, [:], "the Mac's folder anew: forgotten")
idx = SyncIndex(macFolder: "M", deviceFolder: "D", base: ["a": h("a")]); idx.adopt(mac: nil, device: "D"); eq(idx.base, [:], "no token: forgotten")
idx = SyncIndex(macFolder: nil, deviceFolder: nil, base: ["a": h("a")]); idx.adopt(mac: "M", device: "D"); eq(idx.base, [:], "a first round: nothing agreed")
check(Wire.decode(SyncIndex.self, from: Wire.encode(SyncIndex(macFolder: "M", deviceFolder: "D", base: ["k": "v"]))) == SyncIndex(macFolder: "M", deviceFolder: "D", base: ["k": "v"]),
      "the index round-trips as JSON")

// MARK: - The plan, case by case

func plan(_ base: [String: String], _ mac: [SyncEntry], _ dev: [SyncEntry]) -> SyncPlan {
    Plan.plan(base: base, mac: mac, device: dev, device: "iPhone")
}
func k(_ n: String) -> String { SyncNames.key(n) }
var p = plan([:], [e("a.txt", "A")], [])
eq(p.push, [SyncMove(name: "a.txt", target: "a.txt", size: 1, sha256: h("A"), base: nil)], "new on the Mac: to the device"); check(p.device.isEmpty && p.mac.isEmpty, "and nothing else")
p = plan([:], [], [e("b.txt", "B")])
eq(p.device, [SyncStep(.send, "b.txt", sha256: h("B"))], "new on the device: it sends it")
eq(p.pull, [SyncMove(name: "b.txt", target: "b.txt", size: 1, sha256: h("B"), base: nil)], "and the Mac takes it where nothing is")
p = plan([k("c"): h("C")], [e("c", "C")], [e("c", "C")])
check(p.isEmpty && p.base == [k("c"): h("C")], "agreed: nothing to do")
p = plan([k("c"): h("C")], [e("c", "C2")], [e("c", "C")])
eq(p.push, [SyncMove(name: "c", target: "c", size: 2, sha256: h("C2"), base: h("C"))], "changed on the Mac: replaces the device's unchanged copy")
check(p.base[k("c")] == h("C"), "the index keeps what was agreed until both agree")
p = plan([k("c"): h("C")], [e("c", "C")], [e("c", "C3")])
eq(p.pull, [SyncMove(name: "c", target: "c", size: 2, sha256: h("C3"), base: h("C"))], "changed on the device: replaces the Mac's unchanged copy")
p = plan([k("c"): h("C")], [e("c", "C4")], [e("c", "C4")])
check(p.isEmpty && p.base[k("c")] == h("C4"), "changed alike on both: agreed on the new bytes")
p = plan([k("n.txt"): h("N")], [e("n.txt", "Nm")], [e("n.txt", "Nd")])
eq(p.conflicts, 1, "changed on both: a conflict")
eq(p.device, [SyncStep(.rename, "n.txt", to: "n (iPhone).txt", sha256: h("Nd")), SyncStep(.send, "n (iPhone).txt", sha256: h("Nd"))],
   "the device's copy renamed, then sent")
eq(p.pull, [SyncMove(name: "n (iPhone).txt", target: "n (iPhone).txt", size: 2, sha256: h("Nd"), base: nil)], "the Mac keeps it under that name")
eq(p.push, [SyncMove(name: "n.txt", target: "n.txt", size: 2, sha256: h("Nm"), base: nil)], "and the Mac's copy takes the name on the device")
check(p.mac.isEmpty, "the Mac's copy is never renamed")
p = plan([:], [e("n.txt", "Nm")], [e("n.txt", "Nd")])
eq(p.conflicts, 1, "never agreed and different: both kept")
p = plan([:], [e("n.txt", "Nm"), e("n (iPhone).txt", "X")], [e("n.txt", "Nd")])
check(p.device.first?.to == "n (iPhone 2).txt", "a conflict's name past one the Mac has")
let stem = String(repeating: "c", count: 190)
p = plan([:], [e(stem + "1.txt", "M1"), e(stem + "2.txt", "M2")], [e(stem + "1.txt", "D1"), e(stem + "2.txt", "D2")])
let conflictNames = p.device.compactMap(\.to)
check(p.conflicts == 2 && Set(conflictNames.map(SyncNames.key)).count == 2, "two long names whose conflicts' names are cut alike: each its own")
p = plan([k("d"): h("D")], [e("d", "D")], [])
eq(p.mac, [SyncStep(.remove, "d", sha256: h("D"))], "deleted on the device, unchanged on the Mac: removed on the Mac"); check(p.push.isEmpty, "not sent back")
p = plan([k("d"): h("D")], [], [e("d", "D")])
eq(p.device, [SyncStep(.remove, "d", sha256: h("D"))], "deleted on the Mac, unchanged on the device: removed on the device")
p = plan([k("d"): h("D")], [e("d", "D2")], [])
check(p.mac.isEmpty && p.push.first?.name == "d" && p.push.first?.base == nil, "deleted on the device, changed on the Mac: it comes back")
p = plan([k("d"): h("D")], [], [e("d", "D3")])
check(p.device == [SyncStep(.send, "d", sha256: h("D3"))] && p.pull.first?.base == nil, "deleted on the Mac, changed on the device: it comes back")
p = plan([k("d"): h("D")], [], [])
check(p.isEmpty && p.base.isEmpty, "deleted on both: forgotten")
p = plan([k("old.txt"): h("R")], [e("old.txt", "R")], [e("new.txt", "R")])
eq(p.mac, [SyncStep(.rename, "old.txt", to: "new.txt", sha256: h("R"))], "renamed on the device: renamed on the Mac")
check(p.device.isEmpty && p.push.isEmpty && p.pull.isEmpty, "and nothing removed or sent")
p = plan([k("old.txt"): h("R")], [e("new.txt", "R")], [e("old.txt", "R")])
eq(p.device, [SyncStep(.rename, "old.txt", to: "new.txt", sha256: h("R"))], "renamed on the Mac: renamed on the device")
p = plan([k("x"): h("R"), k("y"): h("R")], [e("x", "R"), e("y", "R")], [e("x2", "R"), e("y2", "R")])
eq(p.mac.count, 2, "two renames of the same bytes: each matched once")
check(Set(p.mac.compactMap(\.to)) == ["x2", "y2"] && Set(p.mac.map(\.name)) == ["x", "y"], "to two names")
p = plan([k("old"): h("R")], [e("old", "R"), e("new", "Q")], [e("new", "R")])
check(!p.mac.contains { $0.op == "rename" }, "renamed onto a name the Mac has: not a rename")
check(p.mac.contains(SyncStep(.remove, "old", sha256: h("R"))) && p.conflicts == 1, "removed, and the two `new`s both kept")
p = plan([k("old"): h("R")], [e("old", "R2")], [e("new", "R")])
check(!p.mac.contains { $0.op == "rename" } && p.push.contains { $0.name == "old" }, "the Mac changed what the device renamed: no rename, it comes back")
p = plan([:], [], [e("A.txt", "1"), e("a.txt", "2")])
check(p.skippedDevice == 1 && p.pull.count == 1 && p.pull[0].name == "A.txt", "case twins on the device: the first synced, the other left out")
p = plan([:], [e("a.txt", "S")], [e("A.txt", "S")])
check(p.isEmpty && p.base[k("a.txt")] == h("S"), "names of one key with the same bytes: agreed")
p = plan([k("a.txt"): h("S")], [e("a.txt", "S")], [e("A.txt", "S2")])
check(p.pull.first?.name == "A.txt" && p.pull.first?.target == "a.txt" && p.pull.first?.base == h("S"), "the device changed it: kept under the Mac's own name")
p = plan([k("a.txt"): h("S")], [e("a.txt", "S2")], [e("A.txt", "S")])
check(p.push.first?.name == "a.txt" && p.push.first?.target == "A.txt" && p.push.first?.base == h("S"), "the Mac changed it: kept under the device's own name")
var anew = SyncIndex(macFolder: "M", deviceFolder: "D", base: [k("a"): h("A"), k("b"): h("B")])
anew.adopt(mac: "M", device: "D-new")
p = Plan.plan(base: anew.base, mac: [e("a", "A"), e("b", "B")], device: [], device: "iPhone")
check(p.mac.isEmpty && p.push.count == 2, "the device's folder made anew and empty: nothing removed on the Mac, everything sent")
let hostile = [SyncEntry(name: "../x", size: 1, sha256: h("1")), SyncEntry(name: "/etc/passwd", size: 1, sha256: h("2")),
               SyncEntry(name: "a/b", size: 1, sha256: h("3")), SyncEntry(name: ".ssh", size: 1, sha256: h("4")),
               SyncEntry(name: "x\u{0}", size: 1, sha256: h("5")), SyncEntry(name: "ok", size: 1, sha256: "../../etc"),
               SyncEntry(name: "big", size: SyncPolicy.maxFileBytes + 1, sha256: h("6"))]
p = plan([k("../x"): h("1")], [e("../x", "1")], hostile)
check(p.skippedDevice == hostile.count && p.skippedMac == 1 && p.isEmpty, "a hostile listing: every entry left out, nothing done")
p = plan([:], (0..<501).map { e("f\($0)", "\($0)") }, [])
check(p.push.count == FilePolicy.maxFiles && p.later == 1, "501 new files: 500 this round, 1 later")
p = plan([:], [], (0..<(SyncPolicy.maxEntries + 1)).map { e(String(format: "f%05d", $0), "\($0)") })
check(p.skippedDevice == 1 && p.pull.count == FilePolicy.maxFiles && p.later == SyncPolicy.maxEntries - FilePolicy.maxFiles,
      "1,001 files: 1,000 taken, the last left out; 500 this round")
p = plan([k("r"): h("R"), k("g"): h("G")], [e("r", "R")], [e("g", "G"), e("new", "N")])
check(p.device.last?.op == "send" && p.device.first?.op == "remove", "the device's removals before its sends")

// A file held back on one side (over 2 GB, unreadable now) is there: nothing done to it or to the other side's copy.
func hplan(_ base: [String: String], _ mac: [SyncEntry], _ dev: [SyncEntry], macHeld: [String] = [], deviceHeld: [String] = []) -> SyncPlan {
    Plan.plan(base: base, mac: mac, device: dev, device: "iPhone", macHeld: macHeld, deviceHeld: deviceHeld)
}
p = hplan([k("big.mov"): h("B")], [], [e("big.mov", "B")], macHeld: ["big.mov"])
check(p.isEmpty && p.base[k("big.mov")] == h("B") && p.held == 1, "grown past 2 GB on the Mac: the device's older copy stays, what was agreed kept")
p = hplan([k("big.mov"): h("B")], [e("big.mov", "B")], [], deviceHeld: ["big.mov"])
check(p.isEmpty && p.base[k("big.mov")] == h("B"), "held on the device: the Mac's copy never to the Trash")
p = hplan([k("x"): h("X")], [e("x", "X2")], [], deviceHeld: ["X"])
check(p.isEmpty, "held on the device under another case: the Mac's newer copy not pushed onto it")
p = hplan([:], [], [e("new", "N")], macHeld: ["NEW"])
check(p.isEmpty, "new on the device, held on the Mac: not pulled over it")
p = hplan([k("old"): h("R")], [e("old", "R")], [e("new", "R")], deviceHeld: ["old"])
check(p.mac.isEmpty && p.device == [SyncStep(.send, "new", sha256: h("R"))] && p.push.isEmpty && p.pull.count == 1 && p.pull[0].name == "new",
      "held on the device: no rename read into it, the new file just new")
p = hplan([k("old"): h("R")], [], [e("old", "R")], macHeld: ["new"])
check(!p.device.contains { $0.op == "rename" } && p.push.isEmpty, "renamed on the Mac to a name it holds back: no rename onto it")
p = hplan([k("n.txt"): h("N")], [e("n.txt", "Nm")], [e("n.txt", "Nd")], macHeld: ["n (iPhone).txt"])
eq(p.device.first?.to, "n (iPhone 2).txt", "a conflict's copy never takes a held name")
p = hplan([k("a"): h("A")], [e("a", "A")], [e("a", "A")], deviceHeld: ["../a", ".a", "a/b", ""])
check(p.isEmpty && p.held == 0, "hostile held names: none held")
p = hplan([k("a"): h("A")], [e("a", "A")], [], deviceHeld: (0..<(SyncPolicy.maxEntries + 5)).map { "f\($0)" } + ["a"])
check(p.held == SyncPolicy.maxEntries && p.mac == [SyncStep(.remove, "a", sha256: h("A"))], "at most 1,000 held: one past them is not")

// MARK: - The plan's properties: 20,000 random three-way states through a model of both folders

/// A side: key → (its name there, its bytes' name).
typealias Side = [String: (name: String, content: String)]
func entries(_ s: Side) -> [SyncEntry] { s.values.map { e($0.name, $0.content) } }
func agreed(_ a: Side, _ b: Side) -> Bool {
    Set(a.keys) == Set(b.keys) && a.allSatisfy { b[$0.key]?.content == $0.value.content }
}
/// The plan applied as both ends do: each step only if the file is still what it names; removals into a bin.
func apply(_ p: SyncPlan, mac: inout Side, dev: inout Side, macBin: inout [String], devBin: inout [String]) {
    func step(_ s: SyncStep, _ side: inout Side, _ bin: inout [String]) {
        let key = k(s.name)
        guard let f = side[key], f.name == s.name, h(f.content) == s.sha256 else { return }
        switch s.knownOp {
        case .rename?:
            guard let to = s.to, SyncNames.valid(to), side[k(to)] == nil else { return }
            side[key] = nil; side[k(to)] = (to, f.content)
        case .remove?:
            side[key] = nil; bin.append(f.content)
        default: break
        }
    }
    for s in p.mac { step(s, &mac, &macBin) }
    for s in p.device where s.op != "send" { step(s, &dev, &devBin) }
    let macBefore = mac
    // The pushes, from what the Mac has, placed on the device only where `base` says.
    for m in p.push {
        guard let f = macBefore[k(m.name)], f.name == m.name, h(f.content) == m.sha256 else { continue }
        let now = dev[k(m.target)]
        if let b = m.base { guard let now, h(now.content) == b else { continue } } else { guard now == nil else { continue } }
        dev[k(m.target)] = (now?.name ?? m.target, f.content)
    }
    // The pulls: the device sends each `send` step's file, still as named; the Mac places it where `base` says.
    for s in p.device where s.op == "send" {
        guard let f = dev[k(s.name)], f.name == s.name, h(f.content) == s.sha256, let m = p.pull.first(where: { $0.name == s.name }) else { continue }
        let now = mac[k(m.target)]
        if let b = m.base { guard let now, h(now.content) == b else { continue } } else { guard now == nil else { continue } }
        mac[k(m.target)] = (now?.name ?? m.target, f.content)
    }
}
var rng = RNG(x: 0x5111_F01D_E2)
let pool = ["a.txt", "A.txt", "b.txt", "c", "d.md", "e (iPhone).txt", "f", "g.bin"]
let contents = ["1", "2", "3", "4", "5"]
var rounds2Empty = 0, cases = 0
var p1Base: [String: String] = [:]
for _ in 0..<20_000 {
    func randomSide(_ fill: Double) -> Side {
        var s: Side = [:]
        for n in pool where rng.chance(fill) { if s[k(n)] == nil { s[k(n)] = (n, contents[rng.int(contents.count)]) } }
        return s
    }
    var base: [String: String] = [:]
    let agreedSide = randomSide(0.5)
    for (key, f) in agreedSide { base[key] = h(f.content) }
    // Each side starts from what was agreed and changes some of it.
    func drift(_ s: Side) -> Side {
        var out = s
        for (key, f) in s {
            if rng.chance(0.2) { out[key] = nil }
            else if rng.chance(0.2) { out[key] = (f.name, contents[rng.int(contents.count)]) }
            else if rng.chance(0.1) {
                let n = pool[rng.int(pool.count)]
                if out[k(n)] == nil { out[key] = nil; out[k(n)] = (n, f.content) }
            }
        }
        for n in pool where rng.chance(0.15) && out[k(n)] == nil { out[k(n)] = (n, contents[rng.int(contents.count)]) }
        return out
    }
    var mac = drift(agreedSide), dev = drift(agreedSide)
    if rng.chance(0.1) { base = [:] }       // a folder made anew, or a first round
    cases += 1
    // Now and then a file of one side held back this round (over 2 GB, unreadable now): listed by name only.
    var macHeld: [String] = [], devHeld: [String] = []
    if rng.chance(0.3), let key = mac.keys.sorted().randomElement(using: &rng) { macHeld.append(mac[key]!.name) }
    if rng.chance(0.3), let key = dev.keys.sorted().randomElement(using: &rng) { devHeld.append(dev[key]!.name) }
    let heldKeys = Set((macHeld + devHeld).map(k))
    let macListed = mac.filter { !macHeld.map(k).contains($0.key) }
    let devListed = dev.filter { !devHeld.map(k).contains($0.key) }
    let macStart = mac, devStart = dev
    let before = Set(mac.values.map(\.content)).union(dev.values.map(\.content))
    let p1 = Plan.plan(base: base, mac: entries(macListed), device: entries(devListed), device: "iPhone", macHeld: macHeld, deviceHeld: devHeld)
    for key in heldKeys {
        check(!(p1.mac + p1.device).contains { k($0.name) == key || $0.to.map(k) == key }
              && !(p1.push + p1.pull).contains { k($0.name) == key || k($0.target) == key }, "nothing done to a held name: \(key)")
        check(p1.base[key] == base[key], "what was agreed on a held name kept: \(key)")
    }
    // Every name a step or a move writes is one the folder takes; nothing removed that changed since the index.
    for s in p1.mac + p1.device {
        check(SyncNames.valid(s.name) && (s.to.map(SyncNames.valid) ?? true), "a step on a valid name: \(s)")
        if s.op == "remove" { check(base[k(s.name)] == s.sha256, "a removal only of what both last agreed on: \(s)") }
    }
    for m in p1.push + p1.pull { check(SyncNames.valid(m.target) && SyncNames.valid(m.name), "a move on valid names: \(m)") }
    check(Set(p1.push.map { k($0.target) }).count == p1.push.count && Set(p1.pull.map { k($0.target) }).count == p1.pull.count,
          "never two files onto one name")
    // The index moves only on agreement.
    for (key, sha) in p1.base where base[key] != sha {
        check(mac[key].map { h($0.content) } == sha && dev[key].map { h($0.content) } == sha, "the index set only where both agree: \(key)")
    }
    for key in base.keys where p1.base[key] == nil { check(mac[key] == nil && dev[key] == nil, "forgotten only where both lack it: \(key)") }
    var macBin: [String] = [], devBin: [String] = []
    apply(p1, mac: &mac, dev: &dev, macBin: &macBin, devBin: &devBin)
    // Nothing lost: every content both sides had not agreed on is still on a side, or in a bin it went to as asked
    // (what both last agreed on may be replaced by an edit: that is the edit).
    let after = Set(mac.values.map(\.content)).union(dev.values.map(\.content)).union(macBin).union(devBin)
    let agreedBytes = Set(base.values)
    let lost = before.subtracting(after).filter { !agreedBytes.contains(h($0)) }
    check(lost.isEmpty, "nothing lost in a round (\(lost))")
    for key in heldKeys {
        check(mac[key]?.content == macStart[key]?.content && dev[key]?.content == devStart[key]?.content, "a held name as it was on both sides: \(key)")
    }
    if !heldKeys.isEmpty {
        // Readable again: the next round brings the rest in sync.
        let p1b = Plan.plan(base: p1.base, mac: entries(mac), device: entries(dev), device: "iPhone")
        apply(p1b, mac: &mac, dev: &dev, macBin: &macBin, devBin: &devBin)
        p1Base = p1b.base
    } else { p1Base = p1.base }
    check(agreed(mac, dev), "both sides the same after one round: mac \(mac) device \(dev) plan \(p1)")
    let p2 = Plan.plan(base: p1Base, mac: entries(mac), device: entries(dev), device: "iPhone")
    if p2.isEmpty { rounds2Empty += 1 }
    check(p2.isEmpty, "a second round after a whole first is empty: \(p2)")
    check(p2.base.count == mac.count, "the second round's index holds every file")
}
print("ok   \(cases) random three-way states: each in sync after one round, \(rounds2Empty) second rounds empty")

// MARK: - Who, when

eq(SyncPolicy.macTakes(on: false, helloSync: nil, paired: false, locked: true, roundRunning: true), .off, "the switch first")
eq(SyncPolicy.macTakes(on: false, helloSync: 1, paired: true, locked: false, roundRunning: false), .off, "the switch off: off, whatever else")
eq(SyncPolicy.macTakes(on: true, helloSync: nil, paired: true, locked: false, roundRunning: false), .off, "a device that never said sync")
eq(SyncPolicy.macTakes(on: true, helloSync: 1, paired: false, locked: true, roundRunning: true), .notPaired, "then the pairing")
eq(SyncPolicy.macTakes(on: true, helloSync: 1, paired: true, locked: true, roundRunning: true), .locked, "then the lock")
eq(SyncPolicy.macTakes(on: true, helloSync: 1, paired: true, locked: false, roundRunning: true), .busy, "then a round running")
eq(SyncPolicy.macTakes(on: true, helloSync: 1, paired: true, locked: false, roundRunning: false), nil, "else taken")
check(SyncPolicy.deviceSyncs(on: true, connected: true, hostSync: 1, locked: false, sessionPaired: true), "the device lists")
check(!SyncPolicy.deviceSyncs(on: false, connected: true, hostSync: 1, locked: false, sessionPaired: true), "not with its switch off")
check(!SyncPolicy.deviceSyncs(on: true, connected: true, hostSync: 0, locked: false, sessionPaired: true), "not with the Mac's off")
check(!SyncPolicy.deviceSyncs(on: true, connected: true, hostSync: nil, locked: false, sessionPaired: true), "not to an older Mac")
check(!SyncPolicy.deviceSyncs(on: true, connected: true, hostSync: 1, locked: true, sessionPaired: true), "not while locked")
check(!SyncPolicy.deviceSyncs(on: true, connected: true, hostSync: 1, locked: false, sessionPaired: nil), "not before kind 16 says paired")
check(!SyncPolicy.deviceSyncs(on: true, connected: false, hostSync: 1, locked: false, sessionPaired: true), "not disconnected")
let pullMoves = [SyncMove(name: "a", target: "a", size: 1, sha256: h("A"), base: nil), SyncMove(name: "b", target: "B", size: 1, sha256: h("B"), base: h("b"))]
func offer(_ files: [FileTransfer.File]) -> FilePolicy.Offer { FilePolicy.offer(.syncOffer(transfer: 1, files: files))! }
let okOffer = offer([FileTransfer.File(id: 1, name: "a", size: 1, sha256: h("A")), FileTransfer.File(id: 2, name: "b", size: 1, sha256: h("B"))])
eq(SyncPolicy.admits(okOffer, pull: pullMoves)?[2]?.target, "B", "the plan's files taken, each with its move")
check(SyncPolicy.admits(offer([FileTransfer.File(id: 1, name: "a", size: 1, sha256: h("A"))]), pull: pullMoves) != nil, "a part of them taken")
check(SyncPolicy.admits(offer([FileTransfer.File(id: 1, name: "c", size: 1, sha256: h("A"))]), pull: pullMoves) == nil, "a file the plan never asked for: refused")
check(SyncPolicy.admits(offer([FileTransfer.File(id: 1, name: "a", size: 1, sha256: h("X"))]), pull: pullMoves) == nil, "other bytes: refused")
check(SyncPolicy.admits(offer([FileTransfer.File(id: 1, name: "a", size: 2, sha256: h("A"))]), pull: pullMoves) == nil, "another size: refused")
check(SyncPolicy.admits(offer([FileTransfer.File(id: 1, name: "a", size: 1, sha256: h("A")), FileTransfer.File(id: 2, name: "a", size: 1, sha256: h("A"))]),
                        pull: pullMoves) == nil, "one file twice: refused")
check(SyncPolicy.admits(offer([FileTransfer.File(id: 1, name: "../a", size: 1, sha256: h("A"))]), pull: pullMoves) == nil, "a path: refused")
let fromMac = offer([FileTransfer.File(id: 1, name: "a", size: 1, sha256: h("A"), base: ""), FileTransfer.File(id: 2, name: "b", size: 1, sha256: h("B"), base: h("b"))])
let took = SyncPolicy.deviceTakes(fromMac, on: true, listed: true)
check(took?[1]?.base == nil && took?[2]?.base == h("b"), "the device takes the Mac's sync offer, \"\" as no base")
check(SyncPolicy.deviceTakes(fromMac, on: false, listed: true) == nil && SyncPolicy.deviceTakes(fromMac, on: true, listed: false) == nil,
      "not with its switch off, nor without a round of its own")
for (bad, what) in [(FileTransfer.File(id: 1, name: "../a", size: 1, sha256: h("A")), "a path"),
                    (FileTransfer.File(id: 1, name: ".a", size: 1, sha256: h("A")), "a hidden name"),
                    (FileTransfer.File(id: 1, name: "a", size: 1, sha256: nil), "no hash"),
                    (FileTransfer.File(id: 1, name: "a", size: 1, sha256: "x"), "a hash that is not one"),
                    (FileTransfer.File(id: 1, name: "a", size: 1, sha256: h("A"), base: "x"), "a base that is not one"),
                    (FileTransfer.File(id: 1, name: "a", size: SyncPolicy.maxFileBytes + 1, sha256: h("A")), "too big")] {
    check(SyncPolicy.deviceTakes(offer([bad]), on: true, listed: true) == nil, "the device refuses \(what)")
}
check(SyncPolicy.deviceTakes(offer([FileTransfer.File(id: 1, name: "a", size: 1, sha256: h("A")), FileTransfer.File(id: 2, name: "A", size: 1, sha256: h("A"))]),
                             on: true, listed: true) == nil, "two names of one key: refused")
check(!SyncPolicy.stuck(5, recent: []) && SyncPolicy.stuck(5, recent: [5]) && !SyncPolicy.stuck(5, recent: [4]) && SyncPolicy.stuck(5, recent: [3, 5]),
      "the same plan twice in a row asks for no third")
check(SyncPolicy.signature(plan([:], [e("a", "1")], [])) == SyncPolicy.signature(plan([:], [e("a", "1")], []))
      && SyncPolicy.signature(plan([:], [e("a", "1")], [])) != SyncPolicy.signature(plan([:], [e("a", "2")], [])), "a plan's signature")

// MARK: - The words

eq(SyncCopy.roundLine(device: "iPhone", plan: SyncPlan()), "Sync: iPhone is in sync with the Sill Folder.", "nothing to do")
let wordsPlan = plan([k("n.txt"): h("N"), k("gone"): h("G"), k("old"): h("R")], [e("n.txt", "Nm"), e("gone", "G"), e("new.txt", "X"), e("old", "R")],
                     [e("n.txt", "Nd"), e("mine", "Y"), e("renamed", "R")])
eq(SyncCopy.roundLine(device: "iPhone", plan: wordsPlan),
   "Sync: iPhone: 2 files to the device, 2 files from it, 1 file to the Trash, 1 rename, 1 file changed on both sides, both kept.", "a round's counts")
check(!SyncCopy.roundLine(device: "iPhone", plan: wordsPlan).contains("new.txt"), "never a name in the log")
eq(SyncCopy.refusedLine(device: "iPad", .off), "Sync: iPad’s folder was not synced (Sync the Sill Folder with Devices is off).", "refused: the switch")
eq(SyncCopy.refusedLine(device: "iPad", .busy), "Sync: iPad’s folder was not synced (a round was still running).", "refused: busy")
eq(SyncCopy.deviceLine(.older, mac: "Mac mini"), "Update Sill on Mac mini to sync a folder.", "an older Mac")
eq(SyncCopy.deviceLine(.macOff, mac: "Mac mini"), "Turn on Sync the Sill Folder with Devices in Sill’s Settings on Mac mini.", "the Mac's switch off")
eq(SyncCopy.deviceLine(.inSync(skipped: 0), mac: "Mac mini"), "In sync with Mac mini.", "in sync")
eq(SyncCopy.deviceLine(.inSync(skipped: 2), mac: "Mac mini"),
   "In sync with Mac mini. 2 items are left out: folders, links, hidden files and files over 2 GB aren’t synced.", "in sync, two left out")
eq(SyncCopy.deviceLine(.inSync(skipped: 1, unread: 1), mac: "Mac mini"),
   "In sync with Mac mini. 1 item is left out: folders, links, hidden files and files over 2 GB aren’t synced. 1 file can’t be read now and syncs once it can.",
   "in sync, one left out, one unreadable")
eq(SyncCopy.deviceLine(.inSync(skipped: 0, unread: 3), mac: "Mac mini"), "In sync with Mac mini. 3 files can’t be read now and sync once they can.",
   "in sync, three unreadable")
eq(SyncCopy.deviceLine(.refused("tooMany"), mac: "Mac mini"), "The Sill Folder here or on Mac mini holds more than 1,000 files, so nothing syncs.",
   "more than 1,000 files")
eq(SyncCopy.deviceState(on: true, hostSync: 1, hostVersion: "0.8.0", syncs: true, running: false, lastRefusal: nil, skipped: 2, unread: 1),
   .inSync(skipped: 2, unread: 1), "in sync with files unreadable: said in the line")
eq(SyncCopy.deviceLine(.refused("locked"), mac: "Mac mini"), "Mac mini is locked. The folder syncs once it’s unlocked.", "the Mac locked")
eq(SyncCopy.deviceLine(.refused("cantRead"), mac: "Mac mini"), "A file in the Sill Folder on Mac mini can’t be read now, so nothing syncs until it can.",
   "a file on the Mac that cannot be read")
eq(SyncCopy.deviceLine(.unreadable, mac: "Mac mini"), "A file in the Sill Folder can’t be read now, so nothing syncs until it can.", "one on the device")
eq(SyncCopy.deviceState(on: true, hostSync: 1, hostVersion: "0.8.0", syncs: true, running: false, lastRefusal: "locked", skipped: 0, unreadable: true),
   .unreadable, "the device's own unreadable file before the Mac's refusal")
eq(SyncCopy.deviceState(on: true, hostSync: nil, hostVersion: nil, syncs: false, running: false, lastRefusal: nil, skipped: nil), nil, "the CLI: no line")
eq(SyncCopy.deviceState(on: true, hostSync: nil, hostVersion: "0.7.1", syncs: false, running: false, lastRefusal: nil, skipped: nil), .older, "older first")
eq(SyncCopy.deviceState(on: true, hostSync: 0, hostVersion: "0.8.0", syncs: false, running: false, lastRefusal: nil, skipped: nil), .macOff, "then the Mac's switch")
eq(SyncCopy.deviceState(on: false, hostSync: 1, hostVersion: "0.8.0", syncs: false, running: false, lastRefusal: nil, skipped: nil), .off, "then its own")
eq(SyncCopy.deviceState(on: true, hostSync: 1, hostVersion: "0.8.0", syncs: true, running: false, lastRefusal: nil, skipped: 0), .inSync(skipped: 0), "in sync")
eq(SyncCopy.deviceState(on: true, hostSync: 1, hostVersion: "0.8.0", syncs: true, running: true, lastRefusal: nil, skipped: 0), .syncing, "a round running")
for s in [SyncCopy.macSwitch, SyncCopy.macFootnote, SyncCopy.deviceSwitch] { check(!s.lowercased().contains("movie"), "recordings are videos") }

// MARK: - The disk: SyncDisk and FileStore.finishSync on a scratch folder

let fm = FileManager.default
let scratch = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SILL_CHECK_SCRATCH"]
                  ?? fm.currentDirectoryPath + "/.build/checks/folder-sync/scratch-\(getpid())", isDirectory: true)
try? fm.removeItem(at: scratch)
try! fm.createDirectory(at: scratch, withIntermediateDirectories: true)
atexit { try? FileManager.default.removeItem(at: scratch) }
/// SyncDisk as the Mac looks (`lstat`, the hash cache) and as the device looks (FileManager's attributes, no cache).
func diskChecks(useStat: Bool) {
    let root = scratch.appendingPathComponent(useStat ? "stat" : "attributes", isDirectory: true)
    let folder = root.appendingPathComponent("Sill Folder", isDirectory: true)
    let outside = root.appendingPathComponent("outside", isDirectory: true)
    let removed = root.appendingPathComponent("removed", isDirectory: true)
    try! fm.createDirectory(at: outside, withIntermediateDirectories: true)
    func put(_ name: String, _ content: String, in dir: URL? = nil) { try! Data(content.utf8).write(to: (dir ?? folder).appendingPathComponent(name)) }
    func read(_ name: String, in dir: URL? = nil) -> String? {
        (try? Data(contentsOf: (dir ?? folder).appendingPathComponent(name))).map { String(decoding: $0, as: UTF8.self) }
    }
    let disk = SyncDisk(folder: folder, useStat: useStat)
    try! disk.prepare()
    var st = stat()
    check(lstat(folder.path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR, "the folder made")
    let token = disk.token()
    check(token != nil && disk.token() == token, "a token, the same at each read")
    put("a.txt", "A"); put("b.bin", "BB"); put(".DS_Store", "x")
    try! fm.createDirectory(at: folder.appendingPathComponent("sub"), withIntermediateDirectories: true)
    put("secret", "SECRET", in: outside)
    try! fm.createSymbolicLink(atPath: folder.appendingPathComponent("link").path, withDestinationPath: outside.appendingPathComponent("secret").path)
    try! fm.createSymbolicLink(atPath: folder.appendingPathComponent("dirlink").path, withDestinationPath: outside.path)
    put("a:b", "colon")
    var listing = disk.list()
    eq(listing.entries.map(\.name), ["a.txt", "b.bin"], "regular files with valid names only")
    eq(listing.entries.map(\.sha256), [h("A"), h("BB")], "with their SHA-256")
    eq(listing.skipped, 4, "a folder, two links and a name Sill would change left out; hidden files not counted")
    check(listing.complete && listing.unreadable == 0 && !listing.overflow, "a listing of everything: complete")
    check(!listing.entries.contains { $0.sha256 == h("SECRET") }, "a link's target never read")
    eq(disk.state("link"), .other, "a link is other"); eq(disk.state("sub"), .other, "a folder is other"); eq(disk.state("none"), .none, "nothing")
    eq(disk.state("../outside/secret"), .other, "a path is never looked at"); eq(disk.state("a.txt"), .file(h("A")), "a file's hash")
    let sig = disk.signature()
    put("c.txt", "C")
    check(disk.signature() != sig, "the signature moves when a file comes")
    put("a.txt", "A2")
    eq(disk.state("a.txt"), .file(h("A2")), "a change seen (the cache keyed by inode, size and times)")
    check(!disk.rename("a.txt", to: "z.txt", sha256: h("A")), "a rename of a file changed since: not done")
    check(!disk.rename("a.txt", to: "b.bin", sha256: h("A2")), "a rename onto a file: not done")
    check(!disk.rename("a.txt", to: "../escape", sha256: h("A2")) && !fm.fileExists(atPath: root.appendingPathComponent("escape").path), "a rename out of the folder: not done")
    check(!disk.rename("a.txt", to: "link", sha256: h("A2")) && read("secret", in: outside) == "SECRET", "a rename onto a link: not done")
    check(disk.rename("a.txt", to: "z.txt", sha256: h("A2")) && read("z.txt") == "A2" && disk.state("a.txt") == .none, "a rename done")
    let away: (URL) throws -> Void = { try SyncDisk.moveAway($0, into: removed) }
    check(!disk.remove("z.txt", sha256: h("A"), away: away) && read("z.txt") == "A2", "a removal of a file changed since: not done")
    check(!disk.remove("link", sha256: h("SECRET"), away: away) && read("secret", in: outside) == "SECRET", "a link never removed")
    check(disk.remove("z.txt", sha256: h("A2"), away: away) && read("z.txt") == nil && read("z.txt", in: removed) == "A2", "removed into the bin")
    put("z.txt", "A3")
    check(disk.remove("z.txt", sha256: h("A3"), away: away) && read("z 2.txt", in: removed) == "A3", "a second of one name: a free name in the bin")
    // A received file moved into place.
    let staging = folder.appendingPathComponent(SyncDisk.stagingName, isDirectory: true)
    try! fm.createDirectory(at: staging, withIntermediateDirectories: true)
    func staged(_ content: String) -> URL { let u = staging.appendingPathComponent(UUID().uuidString); try! Data(content.utf8).write(to: u); return u }
    var s1 = staged("N")
    check(!disk.place(s1, as: "b.bin", base: nil) && read("b.bin") == "BB", "nothing expected but a file there: not placed")
    check(!disk.place(s1, as: "b.bin", base: h("other")) && read("b.bin") == "BB", "another file there than the plan saw: not placed")
    check(disk.place(s1, as: "b.bin", base: h("BB")) && read("b.bin") == "N", "the file the plan saw: replaced")
    s1 = staged("L")
    check(!disk.place(s1, as: "link", base: nil) && !disk.place(s1, as: "link", base: h("SECRET")) && read("secret", in: outside) == "SECRET",
          "never onto a link, nor through it")
    check(!disk.place(s1, as: "../outside/new", base: nil) && !fm.fileExists(atPath: outside.appendingPathComponent("new").path), "never out of the folder")
    check(disk.place(s1, as: "new.txt", base: nil) && read("new.txt") == "L", "a new file placed")
    listing = disk.list()
    check(!listing.entries.contains { $0.name.hasPrefix(".") }, "the token and the staging folder never listed")
    check(SyncDisk.sha256(fd: Darwin.open(folder.appendingPathComponent("new.txt").path, O_RDONLY)) == h("L"), "the hash of a file")
    // A file that cannot be read now: the listing is not complete (never sent: the file would read as deleted).
    put("locked.txt", "L")
    chmod(folder.appendingPathComponent("locked.txt").path, 0o000)
    listing = disk.list()
    check(listing.complete && listing.unreadable == 1 && listing.held == ["locked.txt"] && !listing.entries.contains { $0.name == "locked.txt" },
          "an unreadable file: held back by name, the rest listed")
    check(listing.entries.contains { $0.name == "new.txt" }, "and the others listed with it")
    chmod(folder.appendingPathComponent("locked.txt").path, 0o644)
    listing = disk.list()
    check(listing.complete && listing.held.isEmpty && listing.entries.contains { $0.name == "locked.txt" }, "readable again: listed")
    try! fm.removeItem(at: folder.appendingPathComponent("locked.txt"))
    // A file grown past 2 GB (sparse: no room taken): held back by name and counted as left out, never read.
    let bigURL = folder.appendingPathComponent("big.mov")
    FileManager.default.createFile(atPath: bigURL.path, contents: Data())
    let bfd = Darwin.open(bigURL.path, O_WRONLY)
    check(bfd >= 0 && ftruncate(bfd, off_t(SyncPolicy.maxFileBytes) + 1) == 0, "a sparse file over 2 GB made"); Darwin.close(bfd)
    let skippedBefore = listing.skipped
    listing = disk.list()
    check(listing.complete && listing.held == ["big.mov"] && listing.skipped == skippedBefore + 1 && listing.unreadable == 0
          && !listing.entries.contains { $0.name == "big.mov" }, "a file over 2 GB: held back by name, left out, not unreadable")
    try! fm.removeItem(at: bigURL)
    // More than 1,000 files: which are listed would shift, so the listing is not complete.
    let many = root.appendingPathComponent("many", isDirectory: true)
    try! fm.createDirectory(at: many, withIntermediateDirectories: true)
    for n in 0...SyncPolicy.maxEntries { FileManager.default.createFile(atPath: many.appendingPathComponent(String(format: "f%05d", n)).path, contents: Data()) }
    let manyListing = SyncDisk(folder: many, useStat: useStat).list()
    check(!manyListing.complete && manyListing.overflow && manyListing.entries.count == SyncPolicy.maxEntries, "1,001 files: not complete")
    chmod(many.appendingPathComponent("f00000").path, 0o000)
    let heldMany = SyncDisk(folder: many, useStat: useStat).list()
    check(heldMany.overflow && heldMany.entries.count + heldMany.held.count == SyncPolicy.maxEntries, "1,001 files, one held back: still 1,000 at most")
    chmod(many.appendingPathComponent("f00000").path, 0o644)
    try! fm.removeItem(at: many)
    // FileStore.finishSync: the Mac's received file, checked against the plan's bytes and marked, then placed by SyncDisk.
    let store = FileStore(destination: folder)
    func receive(_ content: String, file: UInt32) -> FileStore.Staging {
        let s = try! store.open(transfer: 7, file: file); try! store.write(Data(content.utf8), to: s); return s
    }
    var got = try? store.finishSync(receive("Q", file: 1), size: 1, sha256: h("Q"), name: "q.txt", base: nil, device: "iPad", disk: disk)
    check(got == true && read("q.txt") == "Q", "finishSync: kept where nothing was")
    got = try? store.finishSync(receive("Q2", file: 2), size: 2, sha256: h("Q2"), name: "q.txt", base: nil, device: "iPad", disk: disk)
    check(got == false && read("q.txt") == "Q", "finishSync: a file there the plan did not see: left, not an error")
    got = try? store.finishSync(receive("Q3", file: 3), size: 2, sha256: h("Q3"), name: "q.txt", base: h("Q"), device: "iPad", disk: disk)
    check(got == true && read("q.txt") == "Q3", "finishSync: replaces what the plan saw")
    do { _ = try store.finishSync(receive("XX", file: 4), size: 2, sha256: h("YY"), name: "x.txt", base: nil, device: "iPad", disk: disk); check(false, "damaged kept") }
    catch { check((error as? FileStore.Failure) == .damaged && read("x.txt") == nil, "finishSync: other bytes than the sender's: damaged") }
    check(((try? fm.contentsOfDirectory(atPath: staging.path)) ?? ["?"]).isEmpty, "no staging file left")
}
diskChecks(useStat: true)
diskChecks(useStat: false)

print(failures == 0 ? "ok   folder-sync: \(checks) checks" : "FAIL folder-sync: \(failures) of \(checks) checks failed")
exit(failures == 0 ? 0 : 1)
