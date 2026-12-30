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
var hello = Hello(appVersion: "0.7.1", files: 1)
check(!json(hello).contains("sync"), "a hello without it leaves the key out")
hello.sync = SyncPolicy.generation
check(json(hello).contains(#""sync":1"#) && Wire.decode(Hello.self, from: Wire.encode(hello))?.sync == 1, "the hello's sync: 1, read back")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.7.0","files":1}"#.utf8))?.sync == nil, "an older device's hello: sync nil")
var list = WindowList(macName: "Mac", windows: [], active: .desktop, launchID: "L", hostVersion: "0.7.1", protocol: 1)
check(!json(list).contains("sync"), "a list without it leaves the key out")
list.sync = 1
check(json(list).contains(#""sync":1"#) && Wire.decode(WindowList.self, from: Wire.encode(list))?.sync == 1, "the list's sync: 1, read back")
eq(SyncPolicy.listValue(identity: false, on: true), nil, "no identity (the CLI's plain door): left out")
eq(SyncPolicy.listValue(identity: true, on: false), 0, "the switch off: 0")
eq(SyncPolicy.listValue(identity: true, on: true), 2, "on: 2 (folders inside it too)")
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

// MARK: - Changed again before the next listing (SyncIndex.settle, 2026-12-30)

/// A round as the Mac runs it (FolderSync.listed), the index kept.
func round(_ i: inout SyncIndex, _ mac: [SyncEntry], _ dev: [SyncEntry], depth: Int = 1) -> SyncPlan {
    i.settle(mac: mac, device: dev, depth: depth)
    let p = Plan.plan(base: i.base, mac: mac, device: dev, device: "iPhone", depth: depth)
    i.close(p, mac: mac, device: dev, depth: depth)
    return p
}
/// The index after a round of `mac` and `dev`, with `base` agreed before it, written and read as on the disk.
func after(_ base: [String: String], _ mac: [SyncEntry], _ dev: [SyncEntry], depth: Int = 1) -> SyncIndex {
    var i = SyncIndex(macFolder: "M", deviceFolder: "D", base: base)
    _ = round(&i, mac, dev, depth: depth)
    return Wire.decode(SyncIndex.self, from: Wire.encode(i))!
}
do {
    let was = [k("n.txt"): h("0")]
    var i = after(was, [e("n.txt", "1")], [e("n.txt", "0")])
    var p = round(&i, [e("n.txt", "2")], [e("n.txt", "1")])
    check(p.conflicts == 0 && p.device.isEmpty && p.push == [SyncMove(name: "n.txt", target: "n.txt", size: 1, sha256: h("2"), base: h("1"))],
          "saved twice on the Mac, the first on the device by then: the second goes across: \(p)")
    i = after(was, [e("n.txt", "0")], [e("n.txt", "1")])
    p = round(&i, [e("n.txt", "1")], [e("n.txt", "2")])
    check(p.conflicts == 0 && p.push.isEmpty && p.pull == [SyncMove(name: "n.txt", target: "n.txt", size: 1, sha256: h("2"), base: h("1"))],
          "saved twice on the device, the first on the Mac by then: the second comes: \(p)")
    i = after([:], [e("n.txt", "1")], [])
    p = round(&i, [e("n.txt", "2")], [e("n.txt", "1")])
    check(p.conflicts == 0 && p.push.first?.base == h("1"), "a new file saved again: \(p)")
    i = after([:], [e("n.txt", "1")], [])
    p = round(&i, [], [e("n.txt", "1")])
    check(p.pull.isEmpty && p.device == [SyncStep(.remove, "n.txt", sha256: h("1"))], "a new file deleted once it had crossed: deleted there too: \(p)")
    i = after([:], [e("n.txt", "1")], [])
    p = round(&i, [e("m.txt", "1")], [e("n.txt", "1")])
    check(p.pull.isEmpty && p.push.isEmpty && p.device == [SyncStep(.rename, "n.txt", to: "m.txt", sha256: h("1"))], "renamed once it had crossed: renamed there: \(p)")
    i = after([k("a.txt"): h("1")], [e("b.txt", "1")], [e("a.txt", "1")])
    p = round(&i, [e("b.txt", "2")], [e("b.txt", "1")])
    check(p.conflicts == 0 && p.push.first?.base == h("1"), "renamed on the Mac, then saved: \(p)")
    i = after([k("a.txt"): h("1")], [e("a.txt", "1")], [e("b.txt", "1")])
    p = round(&i, [e("b.txt", "1")], [e("b.txt", "2")])
    check(p.conflicts == 0 && p.pull.first?.base == h("1"), "renamed on the device, then saved: \(p)")
    // Undone on the Mac once the change had crossed: the undo goes across, not the change back.
    i = after(was, [e("n.txt", "1")], [e("n.txt", "0")])
    p = round(&i, [e("n.txt", "0")], [e("n.txt", "1")])
    check(p.pull.isEmpty && p.push.first?.base == h("1"), "undone on the Mac once it had crossed: the undo goes across: \(p)")
    // The copy a conflict made, saved again on the device.
    i = after(was, [e("n.txt", "M")], [e("n.txt", "D")])
    let copy = SyncNames.conflict("n.txt", device: "iPhone", taken: { $0 == k("n.txt") })!
    p = round(&i, [e("n.txt", "M"), e(copy, "D")], [e("n.txt", "M"), e(copy, "D2")])
    check(p.conflicts == 0 && p.pull.first?.base == h("D") && p.push.isEmpty, "a conflict's copy saved again on the device: \(p)")
    // What must stay as it was: both changed, though something was on its way.
    i = after(was, [e("n.txt", "1")], [e("n.txt", "0")])
    p = round(&i, [e("n.txt", "1")], [e("n.txt", "X")])
    check(p.conflicts == 1, "the device changed its own before the Mac's came: both kept: \(p)")
    i = after(was, [e("n.txt", "1")], [e("n.txt", "0")])
    p = round(&i, [e("n.txt", "2")], [e("n.txt", "X")])
    check(p.conflicts == 1, "changed on both, neither as the other had it: both kept: \(p)")
    i = after(was, [e("n.txt", "A")], [e("n.txt", "B")])
    p = round(&i, [e("n.txt", "B")], [e("n.txt", "A")])
    check(p.conflicts == 1, "each has what the other had: both kept: \(p)")
    // An item that is missing says nothing: it may never have come.
    i = after([:], [e("n.txt", "1")], [])
    p = round(&i, [e("n.txt", "1")], [])
    check(p.mac.isEmpty && p.push.count == 1, "sent and not there: sent again, never deleted here: \(p)")
    i = after([:], [], [e("n.txt", "1")])
    p = round(&i, [], [e("n.txt", "1")])
    check(p.device.map(\.op) == ["send"], "asked for and not come: asked for again, never deleted there: \(p)")
    // Once agreed, what was on its way is forgotten: an old version put back on one side is a change there.
    i = after(was, [e("n.txt", "1")], [e("n.txt", "0")])
    _ = round(&i, [e("n.txt", "1")], [e("n.txt", "1")])
    eq(i.macNew, [:], "agreed: nothing on its way"); eq(i.base, [k("n.txt"): h("1")], "and that is what was agreed")
    // Another folder on either side: nothing is taken from before.
    for (m, d) in [("M2", "D"), ("M", "D2")] {
        i = after([:], [e("n.txt", "1")], [])
        i.adopt(mac: m, device: d)
        p = round(&i, [], [e("n.txt", "1")])
        check(p.device.map(\.op) == ["send"], "a folder made anew deletes nothing on the other side: \(p)")
    }
    // Renamed, and renamed back once that had crossed (found by the stories below, 2026-12-30): the old name was agreed on, its
    // side listed it no more, and has it again. That is new there; until then it read as deleted on the other side.
    i = after([k("d.txt"): h("2")], [e("d.txt", "2")], [e("e.txt", "2")])
    p = round(&i, [e("e.txt", "2")], [e("d.txt", "2")])
    check(p.device.isEmpty && p.push.isEmpty && p.pull.isEmpty && p.mac == [SyncStep(.rename, "e.txt", to: "d.txt", sha256: h("2"))],
          "renamed on the device, and back once that had crossed: renamed back on the Mac, deleted nowhere: \(p)")
    i = after([k("b.txt"): h("1")], [e("e.txt", "1")], [e("b.txt", "1")])
    p = round(&i, [e("b.txt", "1"), e("e.txt", "4")], [e("e.txt", "1")])
    check(p.mac.isEmpty && p.device.isEmpty && p.pull.isEmpty && Set(p.push.map(\.name)) == ["b.txt", "e.txt"],
          "renamed on the Mac, back once that had crossed, and a new file under the name between: both go across, nothing is deleted: \(p)")
    // Gone from one side and still on the other: the removal has not crossed. It is asked for again, and nothing comes back.
    i = after([k("x.txt"): h("1")], [], [e("x.txt", "1")])
    p = round(&i, [], [e("x.txt", "1")])
    check(p.pull.isEmpty && p.device == [SyncStep(.remove, "x.txt", sha256: h("1"))], "deleted on the Mac and still on the device: asked for again: \(p)")
    i = after([k("x.txt"): h("1")], [e("x.txt", "1")], [])
    p = round(&i, [e("x.txt", "1")], [])
    check(p.push.isEmpty && p.mac == [SyncStep(.remove, "x.txt", sha256: h("1"))], "deleted on the device and still on the Mac: asked for again: \(p)")
    check(Wire.decode(SyncIndex.self, from: Data(#"{"macFolder":"M","deviceFolder":"D","base":{"k":"v"}}"#.utf8)) == SyncIndex(macFolder: "M", deviceFolder: "D", base: ["k": "v"]),
          "an index saved before reads as it was")
    // Folders: made here and there, then deleted or renamed here before the next listing.
    let d = SyncPaths.maxDepth
    i = after([:], [f("Trip"), e("Trip/a.txt", "1")], [], depth: d)
    p = round(&i, [], [f("Trip"), e("Trip/a.txt", "1")], depth: d)
    check(p.mac.isEmpty && p.pull.isEmpty && p.device.map(\.op) == ["remove"] && p.device.first?.isFolder == true, "a new folder deleted once it had crossed: \(p)")
    i = after([:], [f("Trip"), e("Trip/a.txt", "1")], [], depth: d)
    p = round(&i, [f("Tour"), e("Tour/a.txt", "1")], [f("Trip"), e("Trip/a.txt", "1")], depth: d)
    check(p.mac.isEmpty && p.pull.isEmpty && p.push.isEmpty && p.device.map(\.op) == ["rename"], "a new folder renamed once it had crossed: \(p)")
}
/// The property, over 6,000 random stories of eight rounds: the person saves, adds, deletes and renames at any moment, on
/// one side or on both, and any file of a round may fail to come. Nothing the sync takes from a side was never on the
/// other; and with one side alone changed, nothing is ever kept twice, that side is never touched, and the other ends the same.
do {
    var stories = 0, crossed = 0
    for _ in 0..<6_000 {
        stories += 1
        let who = rng.int(3)        // 0: the Mac's person alone, 1: the device's alone, 2: both
        var mac: Side = [:], dev: Side = [:], next = 0
        func fresh() -> String { next += 1; return "v\(next)" }
        for n in ["a", "b", "c", "d"] where rng.chance(0.6) { let v = fresh(); mac[n] = (n, v); dev[n] = (n, v) }
        var onMac = Set(mac.values.map(\.content)), onDev = onMac
        var index = SyncIndex(macFolder: "M", deviceFolder: "D", base: mac.mapValues { h($0.content) })
        func act(_ s: inout Side) {
            let names = ["a", "b", "c", "d", "e", "f"]
            let n = names[rng.int(names.count)]
            guard let old = s[n] else { s[n] = (n, fresh()); return }
            switch rng.int(4) {
            case 0: s[n] = nil
            case 1: let to = names[rng.int(names.count)]; if s[to] == nil { s[n] = nil; s[to] = (to, old.content) }
            default: s[n] = (n, fresh())
            }
        }
        func edits() {
            if who != 1, rng.chance(0.5) { act(&mac) }
            if who != 0, rng.chance(0.5) { act(&dev) }
            onMac.formUnion(mac.values.map(\.content)); onDev.formUnion(dev.values.map(\.content))
        }
        func one(_ whole: Bool) {
            let had = index.base
            index.settle(mac: entries(mac), device: entries(dev))
            if index.base != had { crossed += 1 }
            var p = Plan.plan(base: index.base, mac: entries(mac), device: entries(dev), device: "iPhone")
            index.close(p, mac: entries(mac), device: entries(dev))
            if who != 2 { check(p.conflicts == 0, "one side alone changed: never kept twice: \(p) mac \(mac) dev \(dev)") }
            if !whole { edits(); p.push.removeAll { _ in rng.chance(0.3) }; p.pull.removeAll { _ in rng.chance(0.3) } }
            let macWas = mac, devWas = dev
            var bins: [String] = [], bins2: [String] = []
            apply(p, mac: &mac, dev: &dev, macBin: &bins, devBin: &bins2)
            for gone in Set(macWas.values.map(\.content)).subtracting(mac.values.map(\.content)) { check(onDev.contains(gone), "taken from the Mac, never on the device: \(gone) \(p)") }
            for gone in Set(devWas.values.map(\.content)).subtracting(dev.values.map(\.content)) { check(onMac.contains(gone), "taken from the device, never on the Mac: \(gone) \(p)") }
            if who == 0 { check(agreed(mac, macWas), "the Mac's person alone changed anything: the Mac's folder as they left it: \(macWas) \(mac) \(p)") }
            if who == 1 { check(agreed(dev, devWas), "the device's person alone changed anything: its folder as they left it: \(devWas) \(dev) \(p)") }
            onMac.formUnion(mac.values.map(\.content)); onDev.formUnion(dev.values.map(\.content))
        }
        for _ in 0..<8 { edits(); one(false) }
        for _ in 0..<3 { one(true) }
        check(agreed(mac, dev), "left alone, both sides end the same: \(mac) \(dev)")
    }
    check(crossed > 1_000, "the stories reach what crossed and changed again (\(crossed))")
    print("ok   \(stories) random stories of eight rounds, changed at any moment: \(crossed) times something had crossed and changed again")
}

// MARK: - Folders inside it (docs/files-sync-plan.md §11): paths, the wire's generation 2, the plan over trees

let D = SyncPaths.maxDepth
func f(_ path: String, leftOut: Bool = false) -> SyncEntry { SyncEntry.folder(path, leftOut: leftOut) }
func dplan(_ base: [String: String], _ mac: [SyncEntry], _ dev: [SyncEntry], macHeld: [String] = [], deviceHeld: [String] = []) -> SyncPlan {
    Plan.plan(base: base, mac: mac, device: dev, device: "iPhone", macHeld: macHeld, deviceHeld: deviceHeld, depth: D)
}
func pk(_ path: String) -> String { SyncPaths.key(path) }
let M = SyncPaths.folderMark
// Paths: every part a name the folder takes, at most 9 parts and 400 bytes, cut and joined by scalars.
for bad in ["", "/", "/a", "a/", "a//b", "../a", "a/../b", "a/./b", "a/.hidden", "./a", "a/b\u{0}c", "a:b/c", "a/b:c", "a/ b", "a/b ",
            "a/x\u{202E}y", "a/\u{200B}", (1...10).map { "p\($0)" }.joined(separator: "/"), "a/" + String(repeating: "b", count: 399),
            [String](repeating: String(repeating: "x", count: 133), count: 3).joined(separator: "/")] {
    check(!SyncPaths.valid(bad, depth: D), "not a path the folder takes: \(bad.debugDescription)")
}
for good in ["a", "a/b.txt", "Docs/Résumé (final).pdf", "e\u{301}/x", (1...9).map { "p\($0)" }.joined(separator: "/"), "back\\slash/x",
             "a\u{2215}b", String(repeating: "c", count: 200) + "/" + String(repeating: "d", count: 199)] {
    check(SyncPaths.valid(good, depth: D), "a path the folder takes: \(good.debugDescription)")
}
check(!SyncPaths.valid("a/b", depth: 1) && SyncPaths.valid("a", depth: 1), "a round of the top level alone takes no path")
check(!SyncPaths.valid("a/b/c", depth: 2) && SyncPaths.valid("a/b", depth: 2), "a round's depth bounds a path")
check(!SyncPaths.valid((1...10).map { "p\($0)" }.joined(separator: "/"), depth: 50), "never deeper than SyncPaths.maxDepth, whatever is asked")
eq(SyncPaths.parts("a\u{2215}b"), ["a\u{2215}b"], "a slash look-alike is a character of one part, never a separator")
eq(SyncPaths.parts("a/\u{301}b"), ["a", "\u{301}b"], "a part that starts with a combining mark is cut at the \"/\" before it")
eq(SyncPaths.parent("a/\u{301}b"), "a", "…and its folder is the part before it"); eq(SyncPaths.last("a/\u{301}b"), "\u{301}b", "…its last part")
check(SyncPaths.inside("a/\u{301}b", "a") && SyncPaths.inside(pk("a/\u{301}b"), pk("a")), "…inside its folder, by scalars")
check(SyncPaths.inside("a/b", "a") && !SyncPaths.inside("ab", "a") && !SyncPaths.inside("a", "a") && !SyncPaths.inside("a/", "a")
      && SyncPaths.inside("a/b/c", "a/b") && !SyncPaths.inside("a/bc", "a/b"), "inside a folder: its path, a \"/\", more")
eq(SyncPaths.key("Docs/A.TXT"), SyncPaths.key("docs/a.txt"), "a path's key: each part's")
eq(SyncPaths.key("Cafe\u{301}/x"), SyncPaths.key("Café/X"), "NFD and NFC, case: one key")
eq(SyncPaths.relative("a/b/c", to: "a"), "b/c", "a path relative to its folder")
for pkg in ["Pages.app", "Photos Library.photoslibrary", "Notes.rtfd", "Song.band", "x.v2"] { check(SyncPaths.package(pkg), "a package: \(pkg)") }
for plain in ["Docs", "v1.2", "Mr. Smith", "2024.12", "Notes.", "a.b c", "x.\u{E9}t\u{E9}"] { check(!SyncPaths.package(plain), "not a package: \(plain)") }
check(!SyncPaths.validFolder("Pages.app", depth: D) && SyncPaths.validFolder("Docs", depth: D) && !SyncPaths.validFolder("Docs", depth: 1),
      "a folder: never a package, never in a round of the top level")
check(SyncPaths.validFolder((1...8).map { "p\($0)" }.joined(separator: "/"), depth: D)
      && !SyncPaths.validFolder((1...9).map { "p\($0)" }.joined(separator: "/"), depth: D), "a folder 8 deep holds files; 9 deep is left out")
let dg = SyncPaths.digest([("a", h("1")), ("b", nil), ("b/c", h("2"))])
eq(SyncPaths.digest([("b/c", h("2")), ("b", nil), ("a", h("1"))]), dg, "a folder's digest: in any order the same")
check(SyncPaths.digest([("a", h("1")), ("b", nil), ("b/c", h("3"))]) != dg && SyncPaths.digest([("a", h("1")), ("b", nil)]) != dg
      && SyncPaths.digest([("A", h("1")), ("b", nil), ("b/c", h("2"))]) != dg && SyncPaths.digest([("a", nil), ("b", nil), ("b/c", h("2"))]) != dg
      && SyncPaths.digest([]) != dg, "…and other for other bytes, a missing item, another name, a folder for a file")

// The wire: generation 2, the listing's depth and its folders, a step on a folder; nothing new to a peer before them.
eq(SyncPolicy.depth(peer: nil), 1, "a peer that said nothing: the top level"); eq(SyncPolicy.depth(peer: 1), 1, "sync 1: the top level")
eq(SyncPolicy.depth(peer: 2), D, "sync 2: folders inside it"); eq(SyncPolicy.depth(peer: 7), D, "a later generation: folders inside it")
eq(SyncPolicy.roundDepth(hello: 2, listed: D), D, "both took folders: the round has them")
eq(SyncPolicy.roundDepth(hello: 1, listed: D), 1, "a hello that said 1: the top level, whatever its listing says")
eq(SyncPolicy.roundDepth(hello: 2, listed: nil), 1, "a listing that says no depth: the top level")
eq(SyncPolicy.roundDepth(hello: 2, listed: 3), 3, "a shallower listing: as deep as it went")
eq(SyncPolicy.roundDepth(hello: 2, listed: 99), D, "never deeper than this build"); eq(SyncPolicy.roundDepth(hello: 2, listed: -4), 1, "nor shallower than the top")
var hello2 = Hello(appVersion: "0.7.1", files: 1); hello2.sync = SyncPolicy.current
check(json(hello2).contains(#""sync":2"#) && SyncPolicy.macTakes(on: true, helloSync: 2, paired: true, locked: false, roundRunning: false) == nil,
      "this build's hello says sync 2, and a Mac takes its listing")
check(SyncPolicy.deviceSyncs(on: true, connected: true, hostSync: 2, locked: false, sessionPaired: true), "a device lists to a Mac that says 2")
eq(json(FileTransfer.syncList(folder: "T", entries: [f("d", leftOut: true), e("d/a", "a")], skipped: 0, depth: D)),
   #"{"depth":9,"entries":[{"folder":true,"leftOut":true,"name":"d","sha256":"","size":0},{"name":"d\/a","sha256":"\#(h("a"))","size":1}],"folder":"T","op":"syncList","skipped":0}"#,
   "a listing with a folder, deep")
check(!json(FileTransfer.syncList(folder: "T", entries: [e("a", "a")], skipped: 0)).contains("depth")
      && !json(FileTransfer.syncList(folder: "T", entries: [e("a", "a")], skipped: 0)).contains("folder\":true"), "a top-level listing: no depth, no folder")
eq(json(SyncStep(.remove, "d", sha256: "S", folder: true)), #"{"folder":true,"name":"d","op":"remove","sha256":"S"}"#, "a step on a folder")
eq(json(SyncStep(.make, "d/e", sha256: "")), #"{"name":"d\/e","op":"make","sha256":""}"#, "a folder made")
check(!json(SyncStep(.remove, "d", sha256: "S")).contains("folder"), "a step on a file: no folder key")
struct OlderEntry: Decodable { var name: String; var size: UInt64; var sha256: String }
check(Wire.decode(OlderEntry.self, from: Wire.encode(f("d"))) != nil, "a folder's entry still reads as an entry to a reader before it")
let olderStep = Wire.decode(SyncStep.self, from: Data(#"{"op":"make","name":"d","sha256":""}"#.utf8))
check(olderStep?.knownOp == .make && Wire.decode(SyncStep.self, from: Data(#"{"op":"prune","name":"d","sha256":"S","folder":true}"#.utf8))?.isFolder == true,
      "make and prune decode")
let deepList = FileTransfer.syncList(folder: UUID().uuidString, entries: (0..<SyncPolicy.maxEntries).map { i in
    SyncEntry(name: (0..<8).map { _ in String(repeating: "あ", count: 16) }.joined(separator: "/") + "/\(i)", size: SyncPolicy.maxFileBytes, sha256: h("\(i)"))
}, skipped: 0, held: [], depth: D)
check(deepList.entries!.allSatisfy { SyncPaths.valid($0.name, depth: D) } && (deepList.payload?.count ?? .max) < FileTransfer.maxPayload,
      "1,000 items of long, deep Japanese paths fit under the cap (\(deepList.payload?.count ?? -1) bytes)")
let slashy = FileTransfer.syncList(folder: UUID().uuidString, entries: (0..<SyncPolicy.maxEntries).map { i in
    SyncEntry(name: (0..<8).map { _ in String(repeating: "x", count: 48) }.joined(separator: "/") + String(format: "/%04d", i),
              size: SyncPolicy.maxFileBytes, sha256: h("\(i)"))
}, skipped: 0, held: [], depth: D)
check(slashy.entries!.allSatisfy { SyncPaths.valid($0.name, depth: D) } && (slashy.payload?.count ?? .max) < FileTransfer.maxPayload,
      "1,000 items of 400-byte paths, every \"/\" escaped: under the cap (\(slashy.payload?.count ?? -1) bytes)")

// The plan, case by case.
p = dplan([:], [f("a"), e("a/x.txt", "X")], [])
eq(p.device, [SyncStep(.make, "a", sha256: "")], "a new folder on the Mac: made on the device")
eq(p.push, [SyncMove(name: "a/x.txt", target: "a/x.txt", size: 1, sha256: h("X"), base: nil)], "…and its file sent into it")
p = dplan([:], [], [f("e"), f("e/f")])
eq(p.mac, [SyncStep(.make, "e", sha256: ""), SyncStep(.make, "e/f", sha256: "")], "empty folders new on the device: made on the Mac, parents first")
check(p.pull.isEmpty && p.device.isEmpty, "…and nothing sent")
p = dplan([pk("e"): M, pk("e/f"): M], [f("e"), f("e/f")], [f("e"), f("e/f")])
check(p.isEmpty && p.base == [pk("e"): M, pk("e/f"): M], "folders on both: agreed, marked in the index")
p = dplan([:], [f("e")], [f("e")])
check(p.isEmpty && p.base[pk("e")] == M, "a folder made on both sides alike: agreed")
p = dplan([pk("Docs"): M, pk("Docs/n.txt"): h("N")], [f("Docs"), e("Docs/n.txt", "N")], [f("docs"), e("docs/n.txt", "N2")])
eq(p.pull, [SyncMove(name: "docs/n.txt", target: "Docs/n.txt", size: 2, sha256: h("N2"), base: h("N"))],
   "changed on the device in a folder whose case differs: kept in the Mac's own folder")
p = dplan([pk("Docs"): M], [f("Docs"), e("Docs/new.txt", "W")], [f("docs")])
eq(p.push.first?.target, "docs/new.txt", "a new file sent into the device's own folder (its case)"); check(p.device.isEmpty, "…no folder made: it is there")
// A folder deleted on one side.
let tree: [String: String] = [pk("t"): M, pk("t/a"): h("A"), pk("t/s"): M, pk("t/s/b"): h("B")]
let macTree = [f("t"), e("t/a", "A"), f("t/s"), e("t/s/b", "B")]
p = dplan(tree, macTree, [])
eq(p.mac, [SyncStep(.remove, "t", sha256: SyncPaths.digest([("a", h("A")), ("s", nil), ("s/b", h("B"))]), folder: true)],
   "a folder deleted on the device, all it holds as agreed: one removal of the whole folder on the Mac, naming what it holds")
check(p.device.isEmpty && p.push.isEmpty && p.base == tree, "…nothing sent, the index as it was until both lack it")
p = dplan(tree, [], [f("t"), e("t/a", "A"), f("t/s"), e("t/s/b", "B")])
check(p.device.count == 1 && p.device[0].op == "remove" && p.device[0].isFolder && p.device[0].name == "t", "deleted on the Mac: removed whole on the device")
p = dplan(tree, [f("t"), e("t/a", "A2"), f("t/s"), e("t/s/b", "B")], [])
check(!p.mac.contains { $0.isFolder && $0.name == "t" } && p.mac.contains(SyncStep(.remove, "t/s", sha256: SyncPaths.digest([("b", h("B"))]), folder: true)),
      "deleted on the device but a file in it changed on the Mac: the folder stays, its unchanged subfolder goes whole")
eq(p.push.map(\.name), ["t/a"], "…the changed file goes back"); eq(p.device.first, SyncStep(.make, "t", sha256: ""), "…into the folder made again there")
p = dplan(tree, [f("t", leftOut: true), e("t/a", "A"), f("t/s"), e("t/s/b", "B")], [])
check(!p.mac.contains { $0.isFolder && $0.name == "t" } && p.mac.contains(SyncStep(.remove, "t/a", sha256: h("A"))),
      "a folder that holds something left out: never removed whole, its files one by one")
p = dplan(tree, [f("t"), e("t/a", "A"), f("t/s", leftOut: true), e("t/s/b", "B")], [])
check(!p.mac.contains { $0.isFolder } && p.mac.contains(SyncStep(.remove, "t/s/b", sha256: h("B"))), "…nor one whose subfolder holds something left out")
p = dplan(tree, [f("t"), e("t/a", "A"), f("t/s")], [], macHeld: ["t/s/b"])
check(!p.mac.contains { $0.isFolder } && !p.mac.contains { $0.name == "t/s/b" }, "…nor one that holds a file held back")
p = dplan(tree, [f("t", leftOut: true), e("t/a", "A")], [f("t"), e("t/a", "A"), f("t/s"), e("t/s/b", "B")], macHeld: ["t/s"])
check(p.isEmpty && p.base == tree, "a folder held back on the Mac (it cannot be read now): all under it stays on the device, what was agreed kept")
p = dplan(tree, [f("t"), e("t/a", "A"), f("t/s"), e("t/s/b", "B")], [f("t", leftOut: true), e("t/a", "A")], deviceHeld: ["t/s"])
check(p.isEmpty && p.base == tree, "one held back on the device: nothing of it to the Mac's Trash")
p = dplan(tree, [f("t"), e("t/a", "A"), f("t/s"), e("t/s/b", "B"), e("t/s/new", "Q")], [])
check(!p.mac.contains { $0.isFolder && $0.op == "remove" && $0.name != "t/s" } && p.push.map(\.name) == ["t/s/new"]
      && p.device == [SyncStep(.make, "t", sha256: ""), SyncStep(.make, "t/s", sha256: "")], "…and a new file in it comes back, its folders made")
p = dplan([pk("t"): M], [f("t")], [])
eq(p.mac, [SyncStep(.remove, "t", sha256: SyncPaths.digest([]), folder: true)], "an empty folder deleted on the device: to the Trash on the Mac")
// Renamed and moved.
p = dplan(tree, macTree, [f("u"), e("u/a", "A"), f("u/s"), e("u/s/b", "B")])
eq(p.mac, [SyncStep(.rename, "t", to: "u", sha256: SyncPaths.digest([("a", h("A")), ("s", nil), ("s/b", h("B"))]), folder: true)],
   "a folder renamed on the device: one rename on the Mac")
check(p.device.isEmpty && p.push.isEmpty && p.pull.isEmpty, "…nothing removed, nothing sent")
p = dplan([pk("D"): M, pk("F"): M, pk("G"): M, pk("G/a.txt"): h("A"), pk("G/H"): M], [f("D"), f("D/E"), e("D/E/a.txt", "A"), f("D/E/H")],
          [f("D"), f("F"), f("G"), e("G/a.txt", "A"), f("G/H")])
eq(p.device, [SyncStep(.rename, "G", to: "D/E", sha256: SyncPaths.digest([("H", nil), ("a.txt", h("A"))]), folder: true),
              SyncStep(.remove, "F", sha256: SyncPaths.digest([]), folder: true)],
   "a folder moved into a new place and an empty one deleted: the outer matched first, the empty one never taken for the folder inside it")
p = dplan(tree.merging([pk("x"): M]) { a, _ in a }, macTree + [f("x")], [f("x"), f("x/t"), e("x/t/a", "A"), f("x/t/s"), e("x/t/s/b", "B")])
eq(p.mac.map(\.op), ["rename"], "a folder moved into another on the device: one rename"); eq(p.mac.first?.to, "x/t", "…to its new place")
p = dplan(tree, [f("u"), e("u/a", "A"), f("u/s"), e("u/s/b", "B")], [f("t"), e("t/a", "A"), f("t/s"), e("t/s/b", "B")])
check(p.device.count == 1 && p.device[0].op == "rename" && p.device[0].isFolder && p.device[0].to == "u", "renamed on the Mac: one rename on the device")
p = dplan(tree, macTree, [f("u"), e("u/a", "A"), f("u/s"), e("u/s/b", "B"), e("u/new", "N")])
eq(p.mac, [SyncStep(.make, "u", sha256: ""), SyncStep(.rename, "t/s", to: "u/s", sha256: SyncPaths.digest([("b", h("B"))]), folder: true),
           SyncStep(.rename, "t/a", to: "u/a", sha256: h("A")), SyncStep(.prune, "t", sha256: SyncPaths.digest([]), folder: true)],
   "renamed with a new file in it: the new folder made, its unchanged subfolder and file moved in, the emptied one pruned")
eq(p.pull.map(\.name), ["u/new"], "…the new file pulled into it")
p = dplan([pk("a"): M, pk("b"): M, pk("a/f"): h("F")], [f("a"), f("b"), e("a/f", "F")], [f("a"), f("b"), e("b/f", "F")])
eq(p.mac, [SyncStep(.rename, "a/f", to: "b/f", sha256: h("F"))], "a file moved between folders on the device: moved on the Mac")
p = dplan([pk("a"): M, pk("a/f"): h("F")], [f("a"), e("a/f", "F")], [f("a"), f("n"), e("n/f", "F")])
eq(p.mac, [SyncStep(.make, "n", sha256: ""), SyncStep(.rename, "a/f", to: "n/f", sha256: h("F"))], "…into a new folder: made first")
p = dplan([pk("a"): M, pk("a/f"): h("F")], [f("a"), f("n"), e("n/f", "F")], [f("a"), e("a/f", "F")])
eq(p.device, [SyncStep(.make, "n", sha256: ""), SyncStep(.rename, "a/f", to: "n/f", sha256: h("F"))], "moved on the Mac into a new folder: made first on the device")
p = dplan([pk("a"): M, pk("n"): M, pk("a/f"): h("F")], [f("a"), e("a/f", "F")], [f("a"), f("n"), e("n/f", "F")])
eq(p.mac, [SyncStep(.make, "n", sha256: ""), SyncStep(.rename, "a/f", to: "n/f", sha256: h("F"))],
   "moved on the device into a folder the Mac deleted: the folder made again for it")
p = dplan([pk("a"): M, pk("n"): M, pk("a/f"): h("F")], [f("a"), f("n"), e("n/f", "F")], [f("a"), e("a/f", "F")])
eq(p.device, [SyncStep(.make, "n", sha256: ""), SyncStep(.rename, "a/f", to: "n/f", sha256: h("F"))], "…and the other way")
p = dplan([:], [f("e")], [])
eq(p.device, [SyncStep(.make, "e", sha256: "")], "an empty folder new on the Mac: made on the device")
p = dplan(tree, [], [f("t"), e("t/a", "A2"), f("t/s"), e("t/s/b", "B")])
check(p.mac == [SyncStep(.make, "t", sha256: "")] && p.pull.map(\.name) == ["t/a"], "deleted on the Mac, changed on the device: its folder made again, the file back")
p = dplan(tree, [f("t", leftOut: true), e("t/a", "A"), f("t/s"), e("t/s/b", "B")], [f("u"), e("u/a", "A"), f("u/s"), e("u/s/b", "B")])
check(!p.mac.contains { $0.isFolder && $0.op == "rename" && $0.name == "t" }, "a folder that holds something left out: never renamed whole")
// A file on one side, a folder on the other.
p = dplan([pk("x"): h("X")], [e("x", "X")], [f("x"), e("x/y", "Y")])
check(p.isEmpty && p.clashes == 1 && p.base == [pk("x"): h("X")], "a file and a folder of one name: both left as they are, counted")
p = dplan([:], [f("x"), e("x/y", "Y")], [e("X", "X")])
check(p.isEmpty && p.clashes == 1, "…whichever side has which, any case")
// Case twins and Unicode forms on the device.
p = dplan([:], [], [f("A"), e("A/1", "1"), f("a"), e("a/2", "2")])
check(p.skippedDevice == 2 && p.mac == [SyncStep(.make, "A", sha256: "")] && p.pull.map(\.name) == ["A/1"],
      "folders that differ only by case on the device: the first synced, the other left out with all it holds")
p = dplan([:], [], [f("Cafe\u{301}"), e("Cafe\u{301}/x", "1"), f("Café"), e("Café/y", "2")])
check(p.skippedDevice == 2 && p.pull.count == 1, "…or only by Unicode form")
p = dplan([:], [f("Café")], [f("Cafe\u{301}"), e("Cafe\u{301}/x", "1")])
check(p.mac.isEmpty && p.pull.first?.target == "Café/x", "one folder in two forms on the two sides: one folder, its file kept in the Mac's")
// Conflicts in a folder, nested removals, a hostile tree.
p = dplan([pk("d"): M, pk("d/n.txt"): h("N")], [f("d"), e("d/n.txt", "Nm")], [f("d"), e("d/n.txt", "Nd")])
eq(p.device.first, SyncStep(.rename, "d/n.txt", to: "d/n (iPhone).txt", sha256: h("Nd")), "changed on both in a folder: the device's copy beside it")
p = dplan([pk("a"): M, pk("a/b"): M, pk("a/b/c"): h("C")], [f("a"), f("a/b"), e("a/b/c", "C")], [])
eq(p.mac.count, 1, "a folder and the one in it deleted: one removal, of the outer"); eq(p.mac.first?.name, "a", "…the outer")
let hostileTree = [SyncEntry(name: "../x", size: 1, sha256: h("1")), SyncEntry(name: "a/../b", size: 1, sha256: h("2")), f("/abs"), f("a//b"),
                   SyncEntry(name: "nofolder/x", size: 1, sha256: h("3")), { var x = f("s"); x.sha256 = h("4"); return x }(),
                   f("Evil.app"), SyncEntry(name: "Evil.app/x", size: 1, sha256: h("5")), f((1...9).map { "p\($0)" }.joined(separator: "/")),
                   f("ok/"), f(".git"), SyncEntry(name: ".git/config", size: 1, sha256: h("6")), SyncEntry(name: String(repeating: "q", count: 401), size: 1, sha256: h("7"))]
p = dplan([:], [], hostileTree)
check(p.isEmpty && p.skippedDevice == hostileTree.count, "a hostile tree: every path, folder and package left out, nothing done (\(p.skippedDevice))")
p = Plan.plan(base: [:], mac: [], device: [f("d"), e("d/x", "1")], device: "iPhone")
check(p.isEmpty && p.skippedDevice == 2, "folders and paths in a round of the top level: left out")
p = Plan.plan(base: [pk("a"): M, pk("a/f"): h("F")], mac: [], device: [], device: "iPhone")
check(p.isEmpty && p.base.isEmpty, "a round of the top level after one with folders: what was agreed in them forgotten, nothing done")
p = dplan([:], [], (0..<300).flatMap { [f(String(format: "f%03d", $0)), e(String(format: "f%03d/x", $0), "\($0)")] })
check(p.mac.filter { $0.op == "make" }.count == SyncPolicy.maxFolders && p.skippedDevice == 100,
      "a listing of 300 folders: 250 made at most, the rest left out with what they hold (\(p.mac.filter { $0.op == "make" }.count) made)")
// The device's steps fit one message: what does not waits, its sends first, each with its pull.
let longDir = (0..<6).map { _ in String(repeating: "L", count: 50) }.joined(separator: "/")
var bigMac: [SyncEntry] = [], bigDev: [SyncEntry] = [], bigBase: [String: String] = [:]
var prefix = ""
for part in SyncPaths.parts(longDir) { prefix = prefix.isEmpty ? part : prefix + "/" + part; bigMac.append(f(prefix)); bigDev.append(f(prefix)); bigBase[pk(prefix)] = M }
for i in 0..<300 { let n = longDir + String(format: "/%04d-", i) + String(repeating: "z", count: 60) + ".txt"; bigMac.append(e(n, "m\(i)")); bigDev.append(e(n, "d\(i)")) }
p = dplan(bigBase, bigMac, bigDev)
let stepsPayload = FileTransfer.syncPlan(steps: p.device, skipped: 0).payload
check(stepsPayload != nil && p.later > 0 && p.device.contains { $0.op == "send" }, "300 conflicts on long paths: the device's steps fit one message (\(stepsPayload?.count ?? -1) bytes), the rest later (\(p.later))")
check(Set(p.device.filter { $0.op == "send" }.map(\.name)) == Set(p.pull.map(\.name)), "…every send with its pull, every pull with its send")
check((p.device.firstIndex { $0.op == "send" } ?? .max) > (p.device.lastIndex { $0.op == "rename" } ?? -1), "…the renames before the sends")

// The plan's properties over trees: 20,000 random three-way states with folders, applied through a model of both
// folders that does each step only as SyncDisk would (the item still what the step names, a file's folder there, a
// folder's digest the same), then checked: nothing lost, both sides the same after one round, the second round empty.
/// A tree: key → (its path there, its bytes' name, or nil for a folder).
typealias Tree = [String: (name: String, content: String?)]
func treeEntries(_ t: Tree) -> [SyncEntry] { t.values.map { v in v.content.map { e(v.name, $0) } ?? f(v.name) } }
func treeDigest(_ t: Tree, _ k: String) -> String? {
    guard let top = t[k], top.content == nil else { return nil }
    return SyncPaths.digest(t.filter { SyncPaths.inside($0.key, k) }.map { (SyncPaths.relative($0.value.name, to: top.name), $0.value.content.map(h)) })
}
/// Whether `path`'s folder is there in `t` (by key, and by its exact name where `exact`: a device's volume may not
/// ignore case).
func folderThere(_ t: Tree, _ path: String) -> Bool {
    guard let parent = SyncPaths.parent(path) else { return true }
    guard let pf = t[pk(parent)], pf.content == nil else { return false }
    return pf.name == parent
}
func applyTree(_ p: SyncPlan, mac: inout Tree, dev: inout Tree, bin: inout [String]) {
    func step(_ s: SyncStep, _ t: inout Tree) {
        let key = pk(s.name)
        switch s.knownOp {
        case .make?:
            guard t[key] == nil, folderThere(t, s.name) else { return }
            t[key] = (s.name, nil)
        case .rename?:
            guard let to = s.to, t[pk(to)] == nil, folderThere(t, to), !SyncPaths.inside(pk(to), key), let it = t[key], it.name == s.name else { return }
            if s.isFolder {
                guard treeDigest(t, key) == s.sha256 else { return }
                for (j, v) in t where SyncPaths.inside(j, key) {
                    t[j] = nil
                    t[pk(to) + "/" + SyncPaths.relative(j, to: key)] = (to + "/" + SyncPaths.relative(v.name, to: it.name), v.content)
                }
                t[key] = nil; t[pk(to)] = (to, nil)
            } else {
                guard let c = it.content, h(c) == s.sha256 else { return }
                t[key] = nil; t[pk(to)] = (to, c)
            }
        case .remove?, .prune?:
            guard let it = t[key], it.name == s.name else { return }
            if s.isFolder {
                guard it.content == nil, treeDigest(t, key) == s.sha256 else { return }
                for (j, v) in t where SyncPaths.inside(j, key) { if let c = v.content { bin.append(c) }; t[j] = nil }
                t[key] = nil
            } else {
                guard s.knownOp == .remove, let c = it.content, h(c) == s.sha256 else { return }
                bin.append(c); t[key] = nil
            }
        default: break
        }
    }
    for s in p.mac { step(s, &mac) }
    for s in p.device where s.op != "send" { step(s, &dev) }
    let macBefore = mac
    for m in p.push {
        guard let it = macBefore[pk(m.name)], it.name == m.name, let c = it.content, h(c) == m.sha256, folderThere(dev, m.target) else { continue }
        let now = dev[pk(m.target)]
        if let b = m.base { guard let now, now.content.map(h) == b else { continue } } else { guard now == nil else { continue } }
        dev[pk(m.target)] = (now?.name ?? m.target, c)
    }
    for s in p.device where s.op == "send" {
        guard let it = dev[pk(s.name)], it.name == s.name, let c = it.content, h(c) == s.sha256,
              let m = p.pull.first(where: { $0.name == s.name }),
              SyncPaths.parent(m.target).map({ mac[pk($0)] != nil && mac[pk($0)]?.content == nil }) ?? true else { continue }
        let now = mac[pk(m.target)]
        if let b = m.base { guard let now, now.content.map(h) == b else { continue } } else { guard now == nil else { continue } }
        mac[pk(m.target)] = (now?.name ?? m.target, c)
    }
}
func sameTrees(_ a: Tree, _ b: Tree) -> Bool { Set(a.keys) == Set(b.keys) && a.allSatisfy { b[$0.key]?.content == $0.value.content } }
let folderPool = ["D", "D/E", "F", "G", "G/H"]
let filePool = ["t.txt", "u.txt", "D/a.txt", "D/E/b.txt", "D/E/a.txt", "F/c", "F/a.txt", "G/a.txt", "G/H/d"]
var deepCases = 0, deepSecondEmpty = 0, deepFolderRenames = 0, deepFolderRemovals = 0, deepPrunes = 0
for _ in 0..<20_000 {
    func closed(_ t: Tree) -> Tree {
        // Every item's folders there, or the item gone with them.
        var out = t
        var changed = true
        while changed {
            changed = false
            for (k, v) in out where !folderThere(out, v.name) { out[k] = nil; changed = true }
        }
        return out
    }
    func randomTree(_ fill: Double) -> Tree {
        var t: Tree = [:]
        for n in folderPool where rng.chance(fill) { t[pk(n)] = (n, nil) }
        for n in filePool where rng.chance(fill) { t[pk(n)] = (n, contents[rng.int(contents.count)]) }
        return closed(t)
    }
    let agreedTree = randomTree(0.6)
    var base: [String: String] = [:]
    for (k, v) in agreedTree { base[k] = v.content.map(h) ?? M }
    func drift(_ t: Tree) -> Tree {
        var out = t
        for k in t.keys.sorted() where out[k] != nil {
            let v = t[k]!
            if v.content == nil {
                if rng.chance(0.1) { for (j, _) in out where j == k || SyncPaths.inside(j, k) { out[j] = nil } }          // folder deleted
                else if rng.chance(0.1) {                                                                                   // folder renamed or moved
                    let to = folderPool[rng.int(folderPool.count)]
                    if out[pk(to)] == nil, !SyncPaths.inside(pk(to), k), folderThere(out, to) {
                        for (j, w) in out where SyncPaths.inside(j, k) {
                            out[j] = nil; out[pk(to) + "/" + SyncPaths.relative(j, to: k)] = (to + "/" + SyncPaths.relative(w.name, to: v.name), w.content)
                        }
                        out[k] = nil; out[pk(to)] = (to, nil)
                    }
                }
            } else if rng.chance(0.15) { out[k] = nil }
            else if rng.chance(0.2) { out[k] = (v.name, contents[rng.int(contents.count)]) }
            else if rng.chance(0.1) {
                let to = filePool[rng.int(filePool.count)]
                if out[pk(to)] == nil, folderThere(out, to) { out[k] = nil; out[pk(to)] = (to, v.content) }
            }
        }
        for n in folderPool where rng.chance(0.1) && out[pk(n)] == nil && folderThere(out, n) { out[pk(n)] = (n, nil) }
        for n in filePool where rng.chance(0.1) && out[pk(n)] == nil && folderThere(out, n) { out[pk(n)] = (n, contents[rng.int(contents.count)]) }
        return closed(out)
    }
    var mac = drift(agreedTree), dev = drift(agreedTree)
    if rng.chance(0.1) { base = [:] }
    deepCases += 1
    let before = Set(mac.values.compactMap(\.content)).union(dev.values.compactMap(\.content))
    let p1 = dplan(base, treeEntries(mac), treeEntries(dev))
    deepFolderRenames += (p1.mac + p1.device).filter { $0.op == "rename" && $0.isFolder }.count
    deepFolderRemovals += (p1.mac + p1.device).filter { $0.op == "remove" && $0.isFolder }.count
    deepPrunes += (p1.mac + p1.device).filter { $0.op == "prune" }.count
    for (s, side) in p1.mac.map({ ($0, mac) }) + p1.device.map({ ($0, dev) }) {
        check(SyncPaths.valid(s.name, depth: D) && (s.to.map { SyncPaths.valid($0, depth: D) } ?? true), "a step on a valid path: \(s)")
        if s.op == "remove" && !s.isFolder { check(base[pk(s.name)] == s.sha256, "a file's removal only of what both last agreed on: \(s)") }
        if s.isFolder && s.op != "rename" {
            // A folder goes only with what both last agreed on in it.
            for (j, v) in side where SyncPaths.inside(j, pk(s.name)) {
                if let c = v.content, !(p1.mac + p1.device).contains(where: { $0.op == "rename" && pk($0.name) == j }) {
                    check(base[j] == h(c), "a folder removed only with what both agreed on in it: \(s) holds \(v.name)")
                }
            }
        }
    }
    check(p1.mac.filter { $0.op == "make" }.count + p1.device.filter { $0.op == "make" }.count <= 2 * SyncPolicy.maxFolders, "folders made within the cap")
    for (key, sha) in p1.base where base[key] != sha {
        let mv = mac[key].map { $0.content.map(h) ?? M }, dv = dev[key].map { $0.content.map(h) ?? M }
        check(mv == sha && dv == sha, "the index set only where both agree: \(key)")
    }
    for key in base.keys where p1.base[key] == nil { check(mac[key] == nil && dev[key] == nil, "forgotten only where both lack it: \(key)") }
    var bin: [String] = []
    applyTree(p1, mac: &mac, dev: &dev, bin: &bin)
    let after = Set(mac.values.compactMap(\.content)).union(dev.values.compactMap(\.content)).union(bin)
    let lost = before.subtracting(after).filter { !Set(base.values).contains(h($0)) }
    check(lost.isEmpty, "nothing lost in a round of folders (\(lost)) plan \(p1)")
    guard p1.clashes == 0, p1.later == 0 else { continue }
    check(sameTrees(mac, dev), "both trees the same after one round: mac \(mac.mapValues(\.name)) device \(dev.mapValues(\.name)) plan \(p1)")
    let p2 = dplan(p1.base, treeEntries(mac), treeEntries(dev))
    if p2.isEmpty { deepSecondEmpty += 1 }
    check(p2.isEmpty, "a second round after a whole first is empty: \(p2)")
}
check(deepFolderRenames > 100 && deepFolderRemovals > 100 && deepPrunes > 10,
      "the random trees reach folder renames (\(deepFolderRenames)), removals (\(deepFolderRemovals)) and prunes (\(deepPrunes))")
print("ok   \(deepCases) random trees: each in sync after one round, \(deepSecondEmpty) second rounds empty; \(deepFolderRenames) folder renames, \(deepFolderRemovals) folder removals, \(deepPrunes) prunes")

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
check(SyncPolicy.deviceTakes(offer([FileTransfer.File(id: 1, name: "d/a", size: 1, sha256: h("A"))]), on: true, listed: true) == nil
      && SyncPolicy.deviceTakes(offer([FileTransfer.File(id: 1, name: "d/a", size: 1, sha256: h("A"))]), on: true, listed: true, depth: D)?[1]?.target == "d/a",
      "a path taken only in a round with folders")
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
   "In sync with Mac mini. 2 items are left out: folders, links, aliases, hidden files and files over 2 GB aren’t synced.", "in sync, two left out")
eq(SyncCopy.deviceLine(.inSync(skipped: 1, unread: 1), mac: "Mac mini"),
   "In sync with Mac mini. 1 item is left out: folders, links, aliases, hidden files and files over 2 GB aren’t synced. 1 item can’t be read now and syncs once it can.",
   "in sync, one left out, one unreadable")
eq(SyncCopy.deviceLine(.inSync(skipped: 0, unread: 3), mac: "Mac mini"), "In sync with Mac mini. 3 items can’t be read now and sync once they can.",
   "in sync, three unreadable")
eq(SyncCopy.deviceLine(.refused("tooMany"), mac: "Mac mini"), "The Sill Folder here or on Mac mini holds more than 1,000 items or 250 folders, so nothing syncs.",
   "more than 1,000 items or 250 folders")
eq(SyncCopy.deviceState(on: true, hostSync: 1, hostVersion: "0.7.1", syncs: true, running: false, lastRefusal: nil, skipped: 2, unread: 1),
   .inSync(skipped: 2, unread: 1), "in sync with files unreadable: said in the line")
eq(SyncCopy.deviceLine(.refused("locked"), mac: "Mac mini"), "Mac mini is locked. The folder syncs once it’s unlocked.", "the Mac locked")
eq(SyncCopy.deviceLine(.refused("cantRead"), mac: "Mac mini"), "The Sill Folder on Mac mini can’t be read now, so nothing syncs until it can.",
   "the Mac's folder that cannot be read")
eq(SyncCopy.deviceLine(.unreadable, mac: "Mac mini"), "The Sill Folder can’t be read now, so nothing syncs until it can.", "the device's own")
eq(SyncCopy.deviceState(on: true, hostSync: 1, hostVersion: "0.7.1", syncs: true, running: false, lastRefusal: "locked", skipped: 0, unreadable: true),
   .unreadable, "the device's own unreadable folder before the Mac's refusal")
eq(SyncCopy.deviceState(on: true, hostSync: nil, hostVersion: nil, syncs: false, running: false, lastRefusal: nil, skipped: nil), nil, "the CLI: no line")
eq(SyncCopy.deviceState(on: true, hostSync: nil, hostVersion: "0.7.0", syncs: false, running: false, lastRefusal: nil, skipped: nil), .older, "older first")
eq(SyncCopy.deviceState(on: true, hostSync: 0, hostVersion: "0.7.1", syncs: false, running: false, lastRefusal: nil, skipped: nil), .macOff, "then the Mac's switch")
eq(SyncCopy.deviceState(on: false, hostSync: 1, hostVersion: "0.7.1", syncs: false, running: false, lastRefusal: nil, skipped: nil), .off, "then its own")
eq(SyncCopy.deviceState(on: true, hostSync: 1, hostVersion: "0.7.1", syncs: true, running: false, lastRefusal: nil, skipped: 0), .inSync(skipped: 0), "in sync")
eq(SyncCopy.deviceState(on: true, hostSync: 1, hostVersion: "0.7.1", syncs: true, running: true, lastRefusal: nil, skipped: 0), .syncing, "a round running")
for s in [SyncCopy.macSwitch, SyncCopy.macFootnote, SyncCopy.deviceSwitch] { check(!s.lowercased().contains("movie"), "recordings are videos") }
eq(SyncCopy.roundLine(device: "iPhone", plan: dplan(tree, macTree, [])), "Sync: iPhone: 1 folder to the Trash.", "a folder to the Trash, counted")
eq(SyncCopy.roundLine(device: "iPhone", plan: dplan(tree, [], macTree)), "Sync: iPhone: 1 folder removed on the device.", "a folder removed on the device")
eq(SyncCopy.roundLine(device: "iPhone", plan: dplan([:], [f("a"), f("b")], [f("c")])), "Sync: iPhone: 1 folder made on this Mac, 2 folders made on the device.",
   "folders made on each side")
eq(SyncCopy.deviceState(on: true, hostSync: 2, hostVersion: "0.7.1", syncs: true, running: false, lastRefusal: nil, skipped: 1),
   .inSync(skipped: 1, unread: 0, folders: true), "a Mac that takes folders: the line says so")
eq(SyncCopy.deviceLine(.inSync(skipped: 1, folders: true), mac: "Mac mini"),
   "In sync with Mac mini. 1 item is left out: links, aliases, packages, hidden files, files over 2 GB and folders more than 8 deep aren’t synced.",
   "in sync with folders, one left out")
check(SyncCopy.macFootnote.contains("What’s deleted or replaced on one side goes to the Trash on the Mac, or to Removed from Sill Folder on the device."),
      "the Mac's footnote: where what is deleted goes, and the version a change replaces")

// MARK: - What a listing may cost the side that plans

// The fullest listing there is (1,000 items a side, 250 of them folders: the planner takes no more): every folder gone, and as
// many new ones in their place that hold other files. Each folder is worked out once (2026-12-21: until then each new one
// against each gone one, seconds of the queue every device's files go through). Judged against the same listing with nothing
// changed, on whatever machine this is.
do {
    var base: [String: String] = [:], macSide: [SyncEntry] = [], devSide: [SyncEntry] = []
    for i in 0..<250 {
        let a = String(format: "gone%03d", i), b = String(format: "new%03d", i)
        macSide.append(f(a)); devSide.append(f(b)); base[pk(a)] = M
        for part in ["one", "two", "three"] {
            macSide.append(e("\(a)/\(part)", "\(part)\(i)")); base[pk("\(a)/\(part)")] = h("\(part)\(i)")
            devSide.append(e("\(b)/\(part)", i == 249 || part != "two" ? "\(part)\(i)" : "other\(i)"))
        }
    }
    check(macSide.count == SyncPolicy.maxEntries && devSide.count == SyncPolicy.maxEntries && base.count == SyncPolicy.maxEntries, "as many items as a side may list")
    func best(_ dev: [SyncEntry]) -> (Double, SyncPlan) {
        var least = Double.infinity, last: SyncPlan?
        for _ in 0..<3 {
            let t0 = ProcessInfo.processInfo.systemUptime
            last = dplan(base, macSide, dev)
            least = min(least, ProcessInfo.processInfo.systemUptime - t0)
        }
        return (least, last!)
    }
    let (still, same) = best(macSide), (took, p) = best(devSide)
    check(same.isEmpty, "nothing changed: nothing to do")
    check(took < 40 * max(still, 0.001), "every folder another: \(String(format: "%.0f", took * 1000)) ms to plan, with nothing changed \(String(format: "%.1f", still * 1000)) ms")
    print("     the fullest listing planned in \(String(format: "%.0f", took * 1000)) ms, with nothing changed in \(String(format: "%.1f", still * 1000)) ms")
    eq(p.mac.filter { $0.op == "rename" && $0.isFolder }.map(\.name), ["gone249"], "…and the one folder that was renamed found")
}
// A device's listings, a second apart at least.
check(SyncPolicy.listWait(last: nil, now: 5) == 0 && SyncPolicy.listWait(last: 5, now: 5) == 1 && SyncPolicy.listWait(last: 5, now: 5.75) == 0.25
      && SyncPolicy.listWait(last: 5, now: 6) == 0 && SyncPolicy.listWait(last: 5, now: 60) == 0 && SyncPolicy.listWait(last: 9, now: 5) == 0,
      "the first at once, the next a second after, and a clock set back holds nothing up")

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
    var moves = 0
    disk.beforeSwap = { moves += 1 }
    check(!disk.place(s1, as: "b.bin", base: h("other")) && read("b.bin") == "BB" && moves == 0, "another file there than the plan saw: not placed, not even for a moment")
    disk.beforeSwap = nil
    check(disk.place(s1, as: "b.bin", base: h("BB")) && read("b.bin") == "N", "the file the plan saw: replaced")
    s1 = staged("L")
    check(!disk.place(s1, as: "link", base: nil) && !disk.place(s1, as: "link", base: h("SECRET")) && read("secret", in: outside) == "SECRET",
          "never onto a link, nor through it")
    check(!disk.place(s1, as: "../outside/new", base: nil) && !fm.fileExists(atPath: outside.appendingPathComponent("new").path), "never out of the folder")
    check(disk.place(s1, as: "new.txt", base: nil) && read("new.txt") == "L", "a new file placed")
    // The version a file replaces goes where a removed one does (2026-12-21), under its own name, but for a step of one
    // edit on the other side: what came from there under ten minutes before.
    func bin() -> [String: String] {
        Dictionary(uniqueKeysWithValues: ((try? fm.contentsOfDirectory(atPath: removed.path)) ?? []).filter { $0.hasPrefix("doc") }.map { ($0, read($0, in: removed) ?? "?") })
    }
    func replace(_ was: String, _ now: String, at t: Double, _ to: @escaping (URL) throws -> Void) -> Bool {
        disk.place(staged(now), as: "doc.txt", base: h(was), sha256: h(now), away: to, at: t)
    }
    put("doc.txt", "V1")
    check(replace("V1", "V2", at: 1000, away) && read("doc.txt") == "V2" && bin() == ["doc.txt": "V1"], "a changed file: the version it replaced kept, by its own name (\(bin()))")
    check(replace("V2", "V3", at: 1030, away) && read("doc.txt") == "V3" && bin().count == 1, "the other side saves again 30 s later: that step not kept")
    check(replace("V3", "V4", at: 1629, away) && read("doc.txt") == "V4" && bin().count == 1, "nor one that stood 599 s")
    check(replace("V4", "V5", at: 2229, away) && read("doc.txt") == "V5" && bin()["doc 2.txt"] == "V4", "one that stood ten minutes: kept, under a free name (\(bin()))")
    put("doc.txt", "MINE")
    check(replace("MINE", "V6", at: 2230, away) && read("doc.txt") == "V6" && bin()["doc 3.txt"] == "MINE", "what was changed here is kept whenever it is replaced (\(bin()))")
    put("doc.txt", "V5")
    check(replace("V5", "V7", at: 2231, away) && bin()["doc 4.txt"] == "V5", "…also when it is an older version that came from there (\(bin()))")
    struct Full: Error {}
    let kept = bin().count
    let refused = staged("V8")
    check(!disk.place(refused, as: "doc.txt", base: h("V7"), sha256: h("V8"), away: { _ in throw Full() }, at: 9000) && read("doc.txt") == "V7"
          && (try? Data(contentsOf: refused)) == Data("V8".utf8) && bin().count == kept, "nowhere to keep it: not replaced, both files where they were")
    disk.beforeSwap = { put("doc.txt", "JUST SAVED") }
    let late = staged("V8")
    check(!disk.place(late, as: "doc.txt", base: h("V7"), sha256: h("V8"), away: away, at: 9001) && read("doc.txt") == "JUST SAVED" && bin().count == kept
          && (try? Data(contentsOf: late)) == Data("V8".utf8), "a version saved here in that very moment: it stays, nothing replaced (\(read("doc.txt") ?? "gone"))")
    // The same moment in a step of one edit on the other side, whose version is not kept: V7 came at 2231.
    let step = staged("V8")
    put("doc.txt", "V7")
    disk.beforeSwap = { put("doc.txt", "SAVED IN A STEP") }
    check(!disk.place(step, as: "doc.txt", base: h("V7"), sha256: h("V8"), away: away, at: 2261) && read("doc.txt") == "SAVED IN A STEP"
          && bin().count == kept && (try? Data(contentsOf: step)) == Data("V8".utf8),
          "one saved here in the moment of such a step: it stays too, nothing replaced (\(read("doc.txt") ?? "gone"))")
    // Saved here twice: before the move, and again while the version that came out is read.
    put("doc.txt", "V7")
    disk.beforeSwap = { put("doc.txt", "FIRST SAVE") }
    disk.afterSwap = { put("doc.txt", "SECOND SAVE") }
    check(!disk.place(step, as: "doc.txt", base: h("V7"), sha256: h("V8"), away: away, at: 2262) && read("doc.txt") == "SECOND SAVE"
          && bin().count == kept + 1 && bin().values.contains("FIRST SAVE"), "saved here twice in that moment: the newest stays, the one before it kept (\(read("doc.txt") ?? "gone"), \(bin()))")
    // Saved here once, and the received file cannot be read back: what was saved stays all the same.
    let shut = staged("V8")
    put("doc.txt", "V7")
    disk.beforeSwap = { put("doc.txt", "SAVED ONCE") }
    disk.afterSwap = { chmod(folder.appendingPathComponent("doc.txt").path, 0) }
    check(!disk.place(shut, as: "doc.txt", base: h("V7"), sha256: h("V8"), away: away, at: 2263) && read("doc.txt") == "SAVED ONCE",
          "the received file unreadable: never put back over what was saved (\(read("doc.txt") ?? "gone"))")
    chmod(folder.appendingPathComponent("doc.txt").path, 0o644)
    // Saved here and then deleted, so there is nothing to change places with: the saved one is kept.
    let gone = staged("V8")
    put("doc.txt", "V7")
    disk.beforeSwap = { put("doc.txt", "SAVED, DELETED") }
    disk.afterSwap = { try? fm.removeItem(at: folder.appendingPathComponent("doc.txt")) }
    check(!disk.place(gone, as: "doc.txt", base: h("V7"), sha256: h("V8"), away: away, at: 2264) && read("doc.txt") == nil && bin().values.contains("SAVED, DELETED"),
          "deleted here while it was read: not put back, the saved version kept (\(bin()))")
    put("doc.txt", "V7")
    disk.beforeSwap = nil; disk.afterSwap = nil
    check(((try? fm.contentsOfDirectory(atPath: staging.path)) ?? []).allSatisfy { !$0.hasPrefix("old-") }, "no folder left beside the staged files")
    for u in [refused, late, step] { try? fm.removeItem(at: u) }
    try! fm.removeItem(at: folder.appendingPathComponent("doc.txt"))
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
    var got = try? store.finishSync(receive("Q", file: 1), size: 1, sha256: h("Q"), name: "q.txt", base: nil, device: "iPad", disk: disk, away: away)
    check(got == true && read("q.txt") == "Q", "finishSync: kept where nothing was")
    got = try? store.finishSync(receive("Q2", file: 2), size: 2, sha256: h("Q2"), name: "q.txt", base: nil, device: "iPad", disk: disk, away: away)
    check(got == false && read("q.txt") == "Q", "finishSync: a file there the plan did not see: left, not an error")
    got = try? store.finishSync(receive("Q3", file: 3), size: 2, sha256: h("Q3"), name: "q.txt", base: h("Q"), device: "iPad", disk: disk, away: away)
    check(got == true && read("q.txt") == "Q3", "finishSync: replaces what the plan saw")
    put("q.txt", "Q4")
    got = try? store.finishSync(receive("Q5", file: 5), size: 2, sha256: h("Q5"), name: "q.txt", base: h("Q4"), device: "iPad", disk: disk, away: away)
    check(got == true && read("q.txt") == "Q5" && read("q.txt", in: removed) == "Q4", "finishSync: what was made here is kept")
    do { _ = try store.finishSync(receive("XX", file: 4), size: 2, sha256: h("YY"), name: "x.txt", base: nil, device: "iPad", disk: disk, away: away); check(false, "damaged kept") }
    catch { check((error as? FileStore.Failure) == .damaged && read("x.txt") == nil, "finishSync: other bytes than the sender's: damaged") }
    check(((try? fm.contentsOfDirectory(atPath: staging.path)) ?? ["?"]).isEmpty, "no staging file left")
}
diskChecks(useStat: true)
diskChecks(useStat: false)

/// SyncDisk over a tree, both ways of looking: the listing's folders, what it leaves out, each step only on what the plan
/// saw and never outside the folder or through a link, a folder's digest the same as the planner's from the listing.
func deepDiskChecks(useStat: Bool) {
    let root = scratch.appendingPathComponent(useStat ? "deep-stat" : "deep-attributes", isDirectory: true)
    let folder = root.appendingPathComponent("Sill Folder", isDirectory: true)
    let outside = root.appendingPathComponent("outside", isDirectory: true)
    let removed = root.appendingPathComponent("removed", isDirectory: true)
    try! fm.createDirectory(at: outside, withIntermediateDirectories: true)
    func url(_ rel: String, in dir: URL? = nil) -> URL { (dir ?? folder).appendingPathComponent(rel) }
    func put(_ rel: String, _ content: String, in dir: URL? = nil) { try! Data(content.utf8).write(to: url(rel, in: dir)) }
    func mk(_ rel: String, in dir: URL? = nil) { try! fm.createDirectory(at: url(rel, in: dir), withIntermediateDirectories: true) }
    func read(_ rel: String, in dir: URL? = nil) -> String? { (try? Data(contentsOf: url(rel, in: dir))).map { String(decoding: $0, as: UTF8.self) } }
    func there(_ rel: String, in dir: URL? = nil) -> Bool { var st = stat(); return lstat(url(rel, in: dir).path, &st) == 0 }
    let disk = SyncDisk(folder: folder, useStat: useStat)
    try! disk.prepare()
    _ = disk.token()
    put("secret", "SECRET", in: outside)
    mk("D/E"); put("D/a.txt", "A"); put("D/E/b.txt", "B"); mk("F"); put("top.txt", "T")
    mk("Pkg.app/Contents"); put("Pkg.app/Contents/x", "X")
    mk("D/.git"); put("D/.git/config", "G"); put("D/.DS_Store", "x")
    try! fm.createSymbolicLink(atPath: url("L").path, withDestinationPath: outside.path)
    try! fm.createSymbolicLink(atPath: url("D/E/link").path, withDestinationPath: url("secret", in: outside).path)
    // An alias by its bytes, and one the system writes.
    try! Data([0x62, 0x6F, 0x6F, 0x6B, 0, 0, 0, 0, 0x6D, 0x61, 0x72, 0x6B, 0, 0, 0, 0, 1, 2, 3]).write(to: url("F/alias-bytes"))
    var systemAlias = false
    if let bm = try? url("D/a.txt").bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil),
       (try? URL.writeBookmarkData(bm, to: url("F/alias-made"))) != nil {
        systemAlias = true
        let head = (try? Data(contentsOf: url("F/alias-made")))?.prefix(12)
        check(head.map { SyncDisk.aliasBytes($0) } == true, "a Finder alias the system writes starts as an alias does: \(head.map { Array($0) } ?? [])")
    }
    if useStat { print(systemAlias ? "ok   a Finder alias the system writes: known by its bytes" : "note a Finder alias could not be written here: its bytes checked by hand only") }
    let deep = (1...8).map { "d\($0)" }.joined(separator: "/")
    mk(deep + "/too-deep"); put(deep + "/f9", "9"); put(deep + "/too-deep/x", "x")
    var l = disk.list(depth: D)
    let names = l.entries.map(\.name)
    check(l.complete && names.contains("D") && names.contains("D/E") && names.contains("D/a.txt") && names.contains("D/E/b.txt")
          && names.contains("F") && names.contains("top.txt") && names.contains(deep + "/f9"), "the tree listed: folders and the files in them, 8 deep: \(names)")
    check(names.firstIndex(of: "D")! < names.firstIndex(of: "D/a.txt")! && names.firstIndex(of: "D/E")! < names.firstIndex(of: "D/E/b.txt")!,
          "each folder before what it holds")
    check(!names.contains { $0.hasPrefix("Pkg.app") || $0.hasPrefix("L") || $0.contains(".git") || $0.contains(".DS_Store") || $0.contains("alias")
                             || $0.contains("too-deep") || $0.hasSuffix("link") }, "a package, links, hidden items, aliases and a folder 9 deep left out")
    eq(l.skipped, 5 + (systemAlias ? 1 : 0), "counted: the package, two links, the alias, the folder 9 deep (hidden ones not)")
    eq(l.folders, 3 + 8, "its folders counted")
    let byName = Dictionary(uniqueKeysWithValues: l.entries.map { ($0.name, $0) })
    check(byName["D/E"]?.leftOut == true && byName["F"]?.leftOut == true && byName[deep]?.leftOut == true && byName["D"]?.leftOut == nil,
          "a folder that holds something left out says so; hidden items do not count")
    check(!l.entries.contains { $0.sha256 == h("SECRET") }, "a link's target never read")
    let flat = disk.list(depth: 1)
    eq(flat.entries.map(\.name), ["top.txt"], "a round of the top level: its files alone"); eq(flat.skipped, 5, "…its three folders, the package and the link counted")
    // The listing as the planner reads it, and the folder's digest on disk: the same.
    put("D/E/link2", "plain")      // a file, so D/E's digest is read
    try! fm.removeItem(at: url("D/E/link"))
    l = disk.list(depth: D)
    let planned = SyncPaths.digest(l.entries.filter { SyncPaths.inside($0.name, "D") }.map { (SyncPaths.relative($0.name, to: "D"), $0.isFolder ? nil : $0.sha256) })
    eq(disk.folderDigest("D"), planned, "a folder's digest on disk is the one the planner reads from the listing")
    eq(disk.folderDigest("F"), nil, "a folder that holds an alias: no digest (never removed or renamed whole)")
    eq(disk.folderDigest("L"), nil, "a link to a folder: no digest"); eq(disk.folderDigest("Pkg.app"), nil, "a package: none")
    eq(disk.folderDigest(deep), nil, "a folder that holds one too deep: none")
    mk("K"); try! fm.createSymbolicLink(atPath: url("K/l").path, withDestinationPath: url("secret", in: outside).path)
    eq(disk.folderDigest("K"), nil, "a folder that holds a link: none")
    try! fm.removeItem(at: url("K"))
    mk("K2/Inner.app/Contents"); put("K2/Inner.app/Contents/x", "x")
    eq(disk.folderDigest("K2"), nil, "a folder that holds a package: none")
    try! fm.removeItem(at: url("K2"))
    try! fm.removeItem(at: url(deep + "/too-deep")); mk(deep + "/empty-too-deep")
    eq(disk.folderDigest(deep), nil, "a folder that holds an empty one too deep: none")
    // Folders made.
    check(disk.make("N") && disk.make("N/M") && there("N/M"), "folders made, one in the other")
    check(disk.make("N"), "one already there: there")
    check(!disk.make("Q/R") && !there("Q"), "never in a folder that is not there")
    check(!disk.make("L/x") && !fm.fileExists(atPath: url("x", in: outside).path), "never through a link")
    check(!disk.make("New.app") && !there("New.app"), "never a package"); check(!disk.make("../up") && !there("../up"), "never out of the folder")
    check(!disk.make(deep + "/d9") && !there(deep + "/d9"), "never 9 deep")
    check(!disk.make("top.txt"), "never over a file")
    // Renames, files and folders.
    check(disk.rename("D/a.txt", to: "N/a.txt", sha256: h("A")) && read("N/a.txt") == "A" && !there("D/a.txt"), "a file moved between folders")
    check(!disk.rename("N/a.txt", to: "Q/a.txt", sha256: h("A")), "never into a folder that is not there")
    check(!disk.rename("N/a.txt", to: "L/a.txt", sha256: h("A")) && !fm.fileExists(atPath: url("a.txt", in: outside).path), "never through a link")
    check(!disk.rename("N/a.txt", to: "D/E/b.txt", sha256: h("A")) && read("D/E/b.txt") == "B", "never onto a file")
    let dDigest = disk.folderDigest("D")!
    check(!disk.rename("D", to: "D2", sha256: h("wrong"), folder: true) && there("D"), "a folder renamed only if it holds what the plan saw")
    check(!disk.rename("D", to: "D/E/in", sha256: dDigest, folder: true), "never into itself")
    check(!disk.rename("D", to: "Big.app", sha256: dDigest, folder: true), "never to a package's name")
    check(disk.rename("D", to: "N/D2", sha256: dDigest, folder: true) && read("N/D2/E/b.txt") == "B" && !there("D"), "a folder moved with all it holds")
    check(!disk.rename("F", to: "F2", sha256: SyncPaths.digest([]), folder: true) && there("F/alias-bytes"), "a folder that holds an alias: never renamed whole")
    // Removals: a folder whole, only as the plan saw it.
    let away: (URL) throws -> Void = { try SyncDisk.moveAway($0, into: removed) }
    let d2 = disk.folderDigest("N/D2")!
    put("N/D2/E/late.txt", "L")
    check(!disk.remove("N/D2", sha256: d2, folder: true, away: away) && there("N/D2/E/late.txt"), "a folder that changed since: not removed")
    let d2b = disk.folderDigest("N/D2")!
    check(disk.remove("N/D2", sha256: d2b, folder: true, away: away) && !there("N/D2") && read("D2/E/late.txt", in: removed) == "L",
          "removed whole into the bin, all it held with it")
    check(!disk.remove("L", sha256: SyncPaths.digest([]), folder: true, away: away) && read("secret", in: outside) == "SECRET", "a link never removed as a folder")
    check(!disk.remove("F", sha256: SyncPaths.digest([("alias-bytes", nil)]), folder: true, away: away) && there("F"), "a folder holding an alias: never removed whole")
    // Prune: an emptied folder deleted, one with hidden items to the bin.
    mk("P1"); mk("P2"); put("P2/.DS_Store", "x")
    check(disk.prune("P1", sha256: SyncPaths.digest([]), away: away) && !there("P1") && !there("P1", in: removed), "an empty folder pruned: deleted")
    check(disk.prune("P2", sha256: SyncPaths.digest([]), away: away) && !there("P2") && there("P2/.DS_Store", in: removed), "one with a hidden file: to the bin")
    mk("P3"); put("P3/keep", "K")
    check(!disk.prune("P3", sha256: SyncPaths.digest([]), away: away) && read("P3/keep") == "K", "one that holds a file: never pruned")
    // apply: each op, a step from the other side checked again here.
    check(disk.apply(SyncStep(.make, "S", sha256: ""), away: away) && there("S"), "apply: make")
    check(!disk.apply(SyncStep(.make, "../S", sha256: ""), away: away) && !disk.apply(SyncStep(.rename, "top.txt", to: "/tmp/x", sha256: h("T")), away: away)
          && !disk.apply(SyncStep(.remove, "../outside/secret", sha256: h("SECRET")), away: away) && read("secret", in: outside) == "SECRET",
          "apply: a hostile path never acted on")
    check(!disk.apply(SyncStep(.prune, "S", sha256: SyncPaths.digest([])), away: away) && there("S"), "apply: a prune that does not say folder: not done")
    check(!disk.apply(SyncStep(.send, "top.txt", sha256: h("T")), away: away), "apply: a send is not the disk's")
    // A received file into a folder; never through a link, never an alias.
    let staging = url(SyncDisk.stagingName)
    try! fm.createDirectory(at: staging, withIntermediateDirectories: true)
    func staged(_ bytes: Data) -> URL { let u = staging.appendingPathComponent(UUID().uuidString); try! bytes.write(to: u); return u }
    var s1 = staged(Data("IN".utf8))
    check(disk.place(s1, as: "S/in.txt", base: nil) && read("S/in.txt") == "IN", "a file placed into a folder")
    s1 = staged(Data("IN".utf8))
    check(!disk.place(s1, as: "Q/in.txt", base: nil) && !there("Q"), "never into a folder that is not there")
    check(!disk.place(s1, as: "L/in.txt", base: nil) && !fm.fileExists(atPath: url("in.txt", in: outside).path), "never through a link")
    let aliasStaged = staged(Data([0x62, 0x6F, 0x6F, 0x6B, 9, 9, 9, 9, 0x6D, 0x61, 0x72, 0x6B, 0]))
    check(!disk.place(aliasStaged, as: "S/alias", base: nil) && !there("S/alias"), "a received alias never placed")
    // Reading: never through a link on the way.
    eq(disk.open("L/secret"), -1, "a file through a link: never opened"); eq(disk.open(url: url("secret", in: outside)), -1, "a file outside: never opened")
    try! fm.createSymbolicLink(atPath: url("S/lf").path, withDestinationPath: url("secret", in: outside).path)
    eq(disk.open("S/lf"), -1, "a link to a file: never opened")
    let fd = disk.open("S/in.txt")
    check(fd >= 0 && SyncDisk.sha256(fd: fd) == h("IN"), "a file in a folder opened and read"); if fd >= 0 { Darwin.close(fd) }
    // A folder on the way swapped for a link after the listing: every step through it fails, nothing outside touched.
    mk("W"); put("W/w.txt", "W")
    l = disk.list(depth: D)
    try! fm.moveItem(at: url("W"), to: url("W-moved", in: root))
    try! fm.createSymbolicLink(atPath: url("W").path, withDestinationPath: outside.path)
    put("w.txt", "OUT", in: outside)
    check(disk.state("W/w.txt") == .other && !disk.rename("W/w.txt", to: "w.txt", sha256: h("OUT"))
          && !disk.remove("W/w.txt", sha256: h("OUT"), away: away) && read("w.txt", in: outside) == "OUT" && !there("w.txt"),
          "a folder swapped for a link: nothing through it read, moved or removed")
    s1 = staged(Data("X".utf8))
    check(!disk.place(s1, as: "W/new", base: nil) && !fm.fileExists(atPath: url("new", in: outside).path), "…nor written")
    // The folders' cap: none made past it.
    let capRoot = root.appendingPathComponent("cap", isDirectory: true)
    try! fm.createDirectory(at: capRoot, withIntermediateDirectories: true)
    for i in 0..<(SyncPolicy.maxFolders - 1) { try! fm.createDirectory(at: capRoot.appendingPathComponent(String(format: "c%03d", i)), withIntermediateDirectories: true) }
    let capDisk = SyncDisk(folder: capRoot, useStat: useStat)
    check(capDisk.list(depth: D).complete && capDisk.make("last") && !capDisk.make("one-more") && !fm.fileExists(atPath: capRoot.appendingPathComponent("one-more").path),
          "folders made up to 250 in all, none past")
    try! fm.createDirectory(at: capRoot.appendingPathComponent("by-hand"), withIntermediateDirectories: true)
    check(!capDisk.list(depth: D).complete, "251 folders: the listing is not complete (nothing syncs)")
    // FileStore.finishSync into a folder.
    let store = FileStore(destination: folder)
    let st1 = try! store.open(transfer: 8, file: 1); try! store.write(Data("Q".utf8), to: st1)
    check((try? store.finishSync(st1, size: 1, sha256: h("Q"), name: "S/q.txt", base: nil, device: "iPad", disk: disk, away: { _ in })) == true && read("S/q.txt") == "Q",
          "finishSync: kept in a folder")
    let st2 = try! store.open(transfer: 8, file: 2); try! store.write(Data("Q".utf8), to: st2)
    check((try? store.finishSync(st2, size: 1, sha256: h("Q"), name: "../q.txt", base: nil, device: "iPad", disk: disk, away: { _ in })) == false && !there("q.txt", in: root),
          "finishSync: never out of the folder")
}
deepDiskChecks(useStat: true)
deepDiskChecks(useStat: false)

/// What cannot be read is not known, never emptied (the review of 2026-12-21): a folder in the Sill Folder that both sides
/// agreed on and that this side cannot read now, whole or from half way, is held back, and a plan made from that listing
/// removes nothing on the other side; the Sill Folder itself unreadable, no listing. Either side may be the one that looks.
func unreadableChecks(useStat: Bool) {
    let root = scratch.appendingPathComponent(useStat ? "unreadable-stat" : "unreadable-attributes", isDirectory: true)
    let folder = root.appendingPathComponent("Sill Folder", isDirectory: true)
    func url(_ rel: String) -> URL { folder.appendingPathComponent(rel) }
    for d in ["P/In/Deep", "Other"] { try! fm.createDirectory(at: url(d), withIntermediateDirectories: true) }
    for (n, c) in [("P/In/a.txt", "A"), ("P/In/b.txt", "B"), ("P/In/Deep/c.txt", "C"), ("P/p.txt", "P"), ("Other/o.txt", "O"), ("top.txt", "T")] { try! Data(c.utf8).write(to: url(n)) }
    let disk = SyncDisk(folder: folder, useStat: useStat)
    let all = disk.list(depth: D)
    check(all.complete && all.held.isEmpty && all.entries.count == 10, "the tree read: \(all.entries.map(\.name))")
    let agreed = Dictionary(uniqueKeysWithValues: all.entries.map { (pk($0.name), $0.isFolder ? M : $0.sha256) })
    /// Nothing removed, renamed or replaced on either side, whichever side the listing is, and all that was agreed kept.
    func harmless(_ l: SyncDisk.Listing, _ what: String) {
        for mac in [true, false] {
            let p = Plan.plan(base: agreed, mac: mac ? l.entries : all.entries, device: mac ? all.entries : l.entries, device: "iPad",
                              macHeld: mac ? l.held : [], deviceHeld: mac ? [] : l.held, depth: D)
            check(p.isEmpty && p.base == agreed, "\(what), on the \(mac ? "Mac" : "device"): nothing done on either side: \(p.mac + p.device)")
        }
    }
    func judge(_ what: String, held: [String], gone: String) {
        let l = disk.list(depth: D)
        check(l.complete && l.held == held && l.unreadable == held.count && !l.entries.contains { $0.name == gone || SyncPaths.inside($0.name, gone) },
              "\(what): held back by name, never listed as empty: \(l.held), \(l.entries.map(\.name))")
        check(l.entries.first { $0.name == SyncPaths.parent(held[0]) }?.leftOut == true && l.entries.contains { $0.name == "Other/o.txt" } && l.entries.contains { $0.name == "P/p.txt" },
              "\(what): the rest listed, the folder it is in never removed whole")
        harmless(l, what)
        check(disk.folderDigest("P") == nil, "\(what): no digest of the folder it is in")
    }
    let before = disk.signature()
    chmod(url("P/In").path, 0o000)
    judge("a folder that cannot be listed", held: ["P/In"], gone: "P/In")
    check(disk.folderDigest("P/In") == nil, "nor one of its own: never the digest of an empty folder")
    let shut = disk.signature()
    chmod(url("P/In").path, 0o444)      // its names read, nothing in it looked at
    judge("a folder whose items cannot be looked at", held: ["P/In/Deep", "P/In/a.txt", "P/In/b.txt"], gone: "P/In/a.txt")
    chmod(url("P/In").path, 0o755)
    check(disk.list(depth: D).entries.map(\.name) == all.entries.map(\.name), "readable again: listed as before")
    check(shut != before && disk.signature() != shut, "and the look at the folder sees both changes")
    // A read that fails half way (a volume that goes, a bad block): the names it had are no listing.
    for after in [0, 3] {
        var count = 0
        let inside = fm.fileExists(atPath: url("P/In").path) ? { (d: UnsafeMutablePointer<DIR>) -> Bool in
            var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            return fcntl(dirfd(d), F_GETPATH, &path) == 0 && String(cString: path).hasSuffix("/P/In")
        } : { _ in false }
        disk.nextName = { d in
            guard inside(d) else { return readdir(d) }
            count += 1
            guard count > after else { return readdir(d) }
            errno = EIO
            return nil
        }
        judge("a folder whose reading fails after \(after) names", held: ["P/In"], gone: "P/In")
        disk.nextName = { readdir($0) }
        check(count > after, "that reading did fail")
    }
    // The Sill Folder itself: no listing at all, so nothing is planned from it.
    chmod(folder.path, 0o000)
    var l = disk.list(depth: D)
    check(!l.complete && l.unknown && !l.overflow && l.entries.isEmpty && l.held.isEmpty, "the Sill Folder itself unreadable: no listing, not an empty one")
    chmod(folder.path, 0o755)
    disk.nextName = { _ in errno = ENXIO; return nil }
    l = disk.list(depth: 1)
    check(!l.complete && l.unknown, "its volume gone as it is read: no listing, at the top level too")
    disk.nextName = { readdir($0) }
    l = disk.list(depth: D)
    check(l.complete && l.entries == all.entries, "readable again: the next listing goes on")
    // An emptied folder is still one: what was in it is deleted.
    for n in ["P/In/a.txt", "P/In/b.txt", "P/In/Deep"] { try! fm.removeItem(at: url(n)) }
    l = disk.list(depth: D)
    let p = Plan.plan(base: agreed, mac: l.entries, device: all.entries, device: "iPad", macHeld: l.held, depth: D)
    check(l.held.isEmpty && p.device.filter { $0.op == "remove" }.map(\.name).sorted() == ["P/In/Deep", "P/In/a.txt", "P/In/b.txt"], "really emptied: deleted there as before: \(p.device)")
    // The names as FileManager gives them, in either form of an accent.
    for n in ["caf\u{E9}.txt", "cafe\u{301}s.txt", "\u{65E5}\u{672C}.txt"] { try! Data("n".utf8).write(to: url("Other/" + n)) }
    let given = Set(((try? fm.contentsOfDirectory(atPath: url("Other").path)) ?? []).map { Array($0.utf8) })
    let listed = Set(disk.list(depth: D).entries.filter { SyncPaths.inside($0.name, "Other") }.map { Array(SyncPaths.last($0.name).utf8) })
    check(given.count == 4 && listed == given, "names read as they are on the disk")
}
unreadableChecks(useStat: true)
unreadableChecks(useStat: false)


print(failures == 0 ? "ok   folder-sync: \(checks) checks" : "FAIL folder-sync: \(failures) of \(checks) checks failed")
exit(failures == 0 ? 0 : 1)
