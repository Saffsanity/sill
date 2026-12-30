import Foundation
import Network
import CryptoKit

// FileHub with FileStore, LockPolicy and the ledgers, fed a device's kinds 34 and 49 as StreamServer hands them on
// (with the lock's reading as they arrived), on a scratch folder of its own (under .build/checks/file-hub: `scratch` below),
// never ~/Downloads; no network (the connections are never started), no host, no encoder. Both ways: a device's files
// kept, and the Mac's files read and handed to the server one part at a time, as the server's room allows.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: @autoclosure () -> String, line: Int = #line) {
    check(a == b, "\(what()): got \(a), expected \(b)", line: line)
}
let fm = FileManager.default
/// The run's scratch folder: the one module.py gives it (SILL_CHECK_SCRATCH), which it removes however the run ends (a
/// crash or its time limit too), else .build/checks/file-hub/scratch-<pid> for a binary run by hand. Removed here at
/// every exit (`exit` skips a `defer` at the top level, which left one of them behind each run until 2026-11-19).
let scratch = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SILL_CHECK_SCRATCH"]
                  ?? fm.currentDirectoryPath + "/.build/checks/file-hub/scratch-\(getpid())", isDirectory: true)
try? fm.removeItem(at: scratch)
try! fm.createDirectory(at: scratch, withIntermediateDirectories: true)
atexit { try? FileManager.default.removeItem(at: scratch) }
func sha(_ d: Data) -> String { Base64URL.encode(Data(SHA256.hash(data: d))) }
func listing(_ url: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: url.path)) ?? []).filter { $0 != FileStore.stagingName }.sorted() }
func staged(_ url: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: url.appendingPathComponent(FileStore.stagingName).path)) ?? []).sorted() }

/// One hub on its own folder, the messages it sends, and a way to feed it as the server does.
final class Rig {
    let folder: URL
    let gate = LockGate()
    let hub: FileHub
    let parts = PartBox()
    /// The device's last input, as the server stamps it (FileFlow.active).
    let input = InputBox()
    /// The device's picks the hub passed on (onPick).
    let picks = PickBox()
    /// How many transfers run, at each change (onRunning: Sill.app's App Nap hold).
    let running = PickBox()
    /// Each transfer as Sill's menu shows it (onTransfer).
    let shown = TransferBox()
    init(_ name: String, free: UInt64? = nil) {
        folder = scratch.appendingPathComponent(name, isDirectory: true)
        let box = SentBox(), parts = self.parts, input = self.input, picks = self.picks
        hub = FileHub(gate: gate, folder: folder, testFree: free, zipFolder: scratch.appendingPathComponent("zips-\(name)", isDirectory: true),
                      send: { t, c in box.add(t, c) },
                      sendPart: { d, c in parts.add(d, c) }, lastInput: { _ in input.at })
        hub.onPick = { id, transfer in picks.add(id, transfer) }
        let running = self.running
        hub.onRunning = { n in running.add(ObjectIdentifier(running), UInt32(n)) }
        let shown = self.shown
        hub.onTransfer = { id, t in shown.add(id, t) }
        self.box = box
    }
    let box: SentBox
    func feed(_ kind: StreamMessageKind, _ payload: Data, from c: NWConnection, arrived: LockPolicy.Reading = .unlocked) {
        let done = DispatchSemaphore(value: 0)
        hub.received(StreamMessage(kind: kind, timestamp: 0, isKeyframe: false, payload: payload), from: c, arrived: arrived) { done.signal() }
        done.wait()
    }
    func offer(_ t: FileTransfer, from c: NWConnection, arrived: LockPolicy.Reading = .unlocked) { feed(.fileTransfer, t.payload!, from: c, arrived: arrived) }
    func part(_ id: UInt32, total: UInt64, offset: UInt64, _ bytes: Data, from c: NWConnection, arrived: LockPolicy.Reading = .unlocked) {
        feed(.fileChunk, FileChunk.pack(id: id, name: "", total: total, offset: offset, bytes: bytes), from: c, arrived: arrived)
    }
    func flush() { hub.queue.sync {} }
    var sent: [FileTransfer] { flush(); return box.all.map(\.0) }
    func last(_ op: FileOp) -> FileTransfer? { sent.last { $0.knownOp == op } }
    func context(share: Bool = true, gives: Bool = false, takers: Set<NWConnection> = [], away: Bool = false,
                 peers: [NWConnection: (String, Bool)]) {
        var c = FileHub.Context()
        c.share = share; c.gives = gives; c.folder = folder; c.place = "Downloads › Sill"
        for (conn, (name, paired)) in peers {
            c.peers[ObjectIdentifier(conn)] = FileHub.Peer(name: name, paired: paired, takesFiles: takers.contains(conn), away: away)
        }
        hub.update(c); flush()
    }
}
final class PartBox {
    private let lock = NSLock()
    private var items: [(Data, ObjectIdentifier)] = []
    func add(_ d: Data, _ c: NWConnection) { lock.lock(); items.append((d, ObjectIdentifier(c))); lock.unlock() }
    var all: [(Data, ObjectIdentifier)] { lock.lock(); defer { lock.unlock() }; return items }
    /// Each part as the device reads it: its file, total, offset and bytes.
    var unpacked: [(id: UInt32, total: UInt64, offset: UInt64, bytes: Data)] {
        all.compactMap { d, _ in
            guard let h = StreamMessage.parseHeader(d), h.kind == .fileChunk,
                  let p = FileChunk.unpack(d.subdata(in: (d.startIndex + StreamMessage.headerLength)..<d.endIndex)) else { return nil }
            return (p.id, p.total, p.offset, p.bytes)
        }
    }
}
final class InputBox {
    private let lock = NSLock()
    private var value: Double?
    var at: Double? { get { lock.lock(); defer { lock.unlock() }; return value } set { lock.lock(); value = newValue; lock.unlock() } }
}
final class PickBox {
    private let lock = NSLock()
    private var items: [(ObjectIdentifier, UInt32)] = []
    func add(_ id: ObjectIdentifier, _ t: UInt32) { lock.lock(); items.append((id, t)); lock.unlock() }
    var all: [(ObjectIdentifier, UInt32)] { lock.lock(); defer { lock.unlock() }; return items }
}
final class TransferBox {
    private let lock = NSLock()
    private var items: [(ObjectIdentifier, FilesMenu.Transfer)] = []
    func add(_ id: ObjectIdentifier, _ t: FilesMenu.Transfer) { lock.lock(); items.append((id, t)); lock.unlock() }
    var all: [(ObjectIdentifier, FilesMenu.Transfer)] { lock.lock(); defer { lock.unlock() }; return items }
    var states: [FilesMenu.Transfer.State] { all.map(\.1.state) }
}
final class SentBox {
    private let lock = NSLock()
    private var items: [(FileTransfer, ObjectIdentifier)] = []
    func add(_ t: FileTransfer, _ c: NWConnection) { lock.lock(); items.append((t, ObjectIdentifier(c))); lock.unlock() }
    var all: [(FileTransfer, ObjectIdentifier)] { lock.lock(); defer { lock.unlock() }; return items }
}
func connection() -> NWConnection { NWConnection(host: "127.0.0.1", port: 9, using: .tcp) }
extension NWConnection: @retroactive Hashable {
    public static func == (a: NWConnection, b: NWConnection) -> Bool { a === b }
    public func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(self)) }
}

/// A whole transfer from `c`: the offer, every part in 64 KiB, each end. Returns the files' contents by id.
@discardableResult
func send(_ rig: Rig, _ files: [(UInt32, String, Data)], transfer: UInt32, from c: NWConnection) -> FileTransfer? {
    rig.offer(.offer(transfer: transfer, files: files.map { .init(id: $0.0, name: $0.1, size: UInt64($0.2.count)) }), from: c)
    guard rig.last(.answer)?.accept == true else { return rig.last(.answer) }
    for (id, _, data) in files {
        var at = 0
        while at < data.count {
            let n = min(65_536, data.count - at)
            rig.part(id, total: UInt64(data.count), offset: UInt64(at), data.subdata(in: at..<(at + n)), from: c)
            at += n
        }
        rig.offer(.end(transfer: transfer, file: id, sha256: sha(data)), from: c)
    }
    return rig.sent.last
}

// MARK: - A transfer kept whole

let big = Data((0..<300_000).map { UInt8($0 % 249) })
do {
    let rig = Rig("whole")
    let ipad = connection()
    rig.context(peers: [ipad: ("iPad (iPad14,1)", true)])
    let last = send(rig, [(1, "../report:final.pdf", big), (2, "empty", Data()), (3, ".hidden", Data("abc".utf8))], transfer: 7, from: ipad)
    check(rig.sent.first.map { $0.knownOp == .answer && $0.accept == true && $0.transfer == 7 } == true, "the offer accepted at once")
    let acks = rig.sent.filter { $0.knownOp == .ack }
    check(acks.count == 6 && acks.last.map { $0.file == 3 && $0.offset == 3 } == true, "an ack for each part, the last at the last byte: \(acks.count)")
    check(last.map { $0.knownOp == .done && $0.kept == ["File..-report-final.pdf", "empty", "File.hidden"] && $0.place == "Downloads › Sill" } == true,
          "done, with the names as kept and the place: \(String(describing: last))")
    check(listing(rig.folder) == ["File..-report-final.pdf", "File.hidden", "empty"], "three files kept: \(listing(rig.folder))")
    check((try? Data(contentsOf: rig.folder.appendingPathComponent("File..-report-final.pdf"))) == big, "byte for byte")
    check(staged(rig.folder).isEmpty, "nothing left in the staging folder")
    let q = (try? rig.folder.appendingPathComponent("empty").resourceValues(forKeys: [.quarantinePropertiesKey]))?.quarantineProperties
    check((q?["LSQuarantineAgentName"] as? String) == "Sill", "quarantined with Sill as the agent")
    // The same names again: numbered.
    send(rig, [(1, "empty", Data())], transfer: 8, from: ipad)
    check(rig.last(.done)?.kept == ["empty 2"], "the same name again: empty 2")
}

// MARK: - Refusals, in the rule's order, nothing written

do {
    let rig = Rig("refusals")
    let paired = connection(), stranger = connection()
    rig.context(peers: [paired: ("iPad", true), stranger: ("iPhone", false)])
    rig.offer(.offer(transfer: 1, files: [.init(id: 1, name: "a", size: 3)]), from: stranger)
    check(rig.last(.answer).map { $0.accept == false && $0.reason == "notPaired" } == true, "an unpaired session: notPaired")
    let ghost = connection()
    rig.offer(.offer(transfer: 2, files: [.init(id: 1, name: "a", size: 3)]), from: ghost)
    check(rig.last(.answer)?.reason == "notPaired", "a session the coordinator never named: notPaired")
    rig.offer(.offer(transfer: 3, files: [.init(id: 1, name: "a", size: 3)]), from: paired, arrived: .screenLocked)
    check(rig.last(.answer)?.reason == "locked", "an offer that arrived while the Mac read locked: locked, though it is unlocked now")
    rig.gate.set(.offConsole)
    rig.offer(.offer(transfer: 4, files: [.init(id: 1, name: "a", size: 3)]), from: paired)
    check(rig.last(.answer)?.reason == "locked", "off console: locked")
    rig.gate.set(.unlocked)
    rig.context(share: false, peers: [paired: ("iPad", true)])
    rig.offer(.offer(transfer: 5, files: [.init(id: 1, name: "a", size: 3)]), from: paired)
    check(rig.last(.answer)?.reason == "off", "the switch off: off")
    rig.context(peers: [paired: ("iPad", true)])
    rig.offer(FileTransfer(op: "offer", transfer: 6, files: [.init(id: 1, name: "a", size: 3), .init(id: 1, name: "b", size: 3)]), from: paired)
    check(rig.last(.answer)?.reason == "damaged", "an offer with one id twice: refused damaged")
    check(listing(rig.folder).isEmpty && staged(rig.folder).isEmpty, "nothing written for any of them")
    let full = Rig("full", free: 1_000)
    full.context(peers: [paired: ("iPad", true)])
    full.offer(.offer(transfer: 1, files: [.init(id: 1, name: "a", size: 3)]), from: paired)
    check(full.last(.answer)?.reason == "noRoom", "1,000 bytes free: noRoom")
}

// MARK: - The rate, busy, a part with no offer, another total

do {
    let rig = Rig("rate")
    let ipad = connection()
    rig.context(peers: [ipad: ("iPad", true)])
    for t in 0..<10 { rig.offer(.offer(transfer: UInt32(100 + t), files: [.init(id: 1, name: "f", size: 5)]), from: ipad) }
    let answers = rig.sent.filter { $0.knownOp == .answer }
    check(answers.count == 10 && answers[0].accept == true && answers[1].reason == "busy"
          && answers[2...].allSatisfy { $0.reason == "rate" }, "ten offers at once: one taken, one busy, eight past the rate: \(answers.map { $0.reason ?? "yes" })")
    let other = connection()
    rig.context(peers: [ipad: ("iPad", true), other: ("iPhone", true)])
    rig.part(9, total: 5, offset: 0, Data("hello".utf8), from: other)
    check(rig.sent.filter { $0.knownOp == .ack }.isEmpty && listing(rig.folder).isEmpty, "a part with no transfer: dropped, nothing written")
    rig.part(1, total: 6, offset: 0, Data("hello".utf8), from: ipad)
    check(rig.last(.cancel)?.reason == "damaged" && staged(rig.folder).isEmpty, "a part of another total: cancelled damaged, its partial deleted")
}

// MARK: - Stops mid-transfer: a lock, the switch, a cut-off, the device leaving, a quit

func midway(_ rig: Rig, _ c: NWConnection, transfer: UInt32) {
    rig.offer(.offer(transfer: transfer, files: [.init(id: 1, name: "big.bin", size: UInt64(big.count))]), from: c)
    rig.part(1, total: UInt64(big.count), offset: 0, big.subdata(in: 0..<65_536), from: c)
}
do {
    // A session of its own for each stop: the rate takes two offers a second from one connection.
    let rig = Rig("stops")
    var peers: [NWConnection: (String, Bool)] = [:]
    func fresh(paired: Bool = true) -> NWConnection {
        let c = connection(); peers[c] = ("iPad", paired); rig.context(peers: peers); return c
    }
    var c = fresh()
    midway(rig, c, transfer: 1)
    check(staged(rig.folder).count == 1, "one partial while it is on its way")
    rig.part(1, total: UInt64(big.count), offset: 65_536, big.subdata(in: 65_536..<131_072), from: c, arrived: .screenLocked)
    check(rig.last(.cancel)?.reason == "locked" && staged(rig.folder).isEmpty && listing(rig.folder).isEmpty,
          "a part that arrived while the Mac read locked: cancelled locked, the partial deleted")
    c = fresh()
    midway(rig, c, transfer: 2)
    rig.hub.stopAll(.locked, tellPeer: true); rig.flush()
    check(rig.last(.cancel).map { $0.transfer == 2 && $0.reason == "locked" } == true && staged(rig.folder).isEmpty, "the Mac locks: cancelled, deleted")
    c = fresh()
    midway(rig, c, transfer: 3)
    rig.context(share: false, peers: peers)
    check(rig.last(.cancel).map { $0.transfer == 3 && $0.reason == "off" } == true && staged(rig.folder).isEmpty, "the switch off: cancelled off, deleted")
    c = fresh()
    midway(rig, c, transfer: 4)
    peers[c] = ("iPad", false); rig.context(peers: peers)
    check(rig.last(.cancel).map { $0.transfer == 4 && $0.reason == "notPaired" } == true && staged(rig.folder).isEmpty,
          "removed from the trust list: cancelled notPaired, deleted")
    c = fresh()
    midway(rig, c, transfer: 5)
    let before = rig.sent.count
    rig.hub.stop(connection: ObjectIdentifier(c), .lost, tellPeer: false); rig.flush()
    check(rig.sent.count == before && staged(rig.folder).isEmpty, "the device left: nothing sent, its partial deleted")
    c = fresh()
    midway(rig, c, transfer: 6)
    rig.offer(.cancel(transfer: 6, reason: .cancelled), from: c)
    check(staged(rig.folder).isEmpty, "the device's cancel: its partial deleted")
    rig.offer(.cancel(transfer: 99, reason: .cancelled), from: c)
    c = fresh()
    midway(rig, c, transfer: 7)
    let sentBefore = rig.sent.count
    peers.removeValue(forKey: c); rig.context(peers: peers)
    check(staged(rig.folder).isEmpty && rig.sent.count == sentBefore,
          "a session the coordinator no longer lists: its partial deleted, nothing sent to it (it is gone)")
    c = fresh()
    midway(rig, c, transfer: 8)
    rig.hub.quit()
    check(staged(rig.folder).isEmpty && rig.last(.cancel)?.transfer == 8, "a quit: cancelled, deleted")
    check(listing(rig.folder).isEmpty, "nothing kept by any of them")
}

// MARK: - The Mac's files to a device: offered, read in parts as the server's room allows, within the window

func makeFile(_ folder: URL, _ name: String, _ data: Data) -> URL {
    try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(name)
    try! data.write(to: url)
    return url
}
/// Every part the hub hands the server, until it waits for more than room (an ack, the receiver's answer).
func drain(_ rig: Rig, _ c: NWConnection, limit: Int = 10_000) {
    for _ in 0..<limit {
        let before = rig.parts.all.count
        rig.hub.room(c); rig.flush()
        if rig.parts.all.count == before { return }
    }
}
let src = scratch.appendingPathComponent("mac-src", isDirectory: true)
let macBig = Data((0..<300_000).map { UInt8(($0 * 7) % 251) })
let macFiles = [makeFile(src, "../Report:final.pdf", macBig), makeFile(src, "empty.txt", Data()), makeFile(src, "five.txt", Data("12345".utf8))]
do {
    let rig = Rig("give")
    let ipad = connection()
    rig.context(takers: [ipad], peers: [ipad: ("iPad", true)])
    rig.hub.send(macFiles, to: ipad); rig.flush()
    guard let offer = rig.last(.offer), let transfer = offer.transfer, let offered = offer.files else {
        check(false, "the Mac's files offered: \(rig.sent)"); exit(1)
    }
    check(offered.map(\.name) == ["Report-final.pdf", "empty.txt", "five.txt"] && offered.map(\.size) == [300_000, 0, 5]
          && offer.asked == nil, "offered with cleaned names, their sizes, not asked: \(offered.map(\.name))")
    check(Set(offered.map(\.id)).count == 3 && !offered.contains { $0.id == 0 }, "three ids, none twice, none 0")
    check(rig.parts.all.isEmpty, "no part before the device's answer")
    check(rig.running.all.last?.1 == 1, "a transfer to a device runs (the App Nap hold)")
    rig.offer(.accepted(transfer: transfer), from: ipad)
    check(rig.parts.all.count == 1, "accepted: one part handed, then the hub waits for the server's room (\(rig.parts.all.count))")
    drain(rig, ipad)
    let got = rig.parts.unpacked
    check(got.allSatisfy { $0.bytes.count <= 65_536 } && got.count == 6, "parts of at most 64 KiB: \(got.count)")
    var rebuilt: [UInt32: Data] = [:]
    for p in got {
        check(UInt64((rebuilt[p.id] ?? Data()).count) == p.offset, "in order, each at the end of what went before")
        rebuilt[p.id, default: Data()].append(p.bytes)
    }
    check(rebuilt[offered[0].id] == macBig && rebuilt[offered[1].id] == nil && rebuilt[offered[2].id] == Data("12345".utf8),
          "the files go byte for byte, the empty one with no part")
    let ends = rig.sent.filter { $0.knownOp == .end }
    check(ends.map(\.file) == offered.map(\.id) && ends.map(\.sha256) == [sha(macBig), sha(Data()), sha(Data("12345".utf8))],
          "each file's end with its SHA-256, in order")
    // The device acknowledges what it wrote, then says done.
    for p in got { rig.offer(.ack(transfer: transfer, file: p.id, offset: p.offset + UInt64(p.bytes.count)), from: ipad) }
    rig.offer(.done(transfer: transfer, kept: ["Report-final.pdf", "empty.txt", "five.txt"], place: "Files › Sill › From Mac"), from: ipad)
    check(rig.last(.cancel) == nil, "no cancel")
    check(rig.running.all.last?.1 == 0, "and nothing runs once it is done")
    rig.hub.send([macFiles[2]], to: ipad); rig.flush()
    check(rig.sent.filter { $0.knownOp == .offer }.count == 2, "done: the next transfer may start")
}

do {
    // The window: the person using the stream at home (128 KiB), away and using it (64 KiB); acks move it.
    let rig = Rig("window")
    let ipad = connection()
    rig.context(takers: [ipad], peers: [ipad: ("iPad", true)])
    let two = makeFile(src, "two-mb.bin", Data(count: 2_000_000))
    rig.input.at = ProcessInfo.processInfo.systemUptime + 3_600          // using it, for the check's whole run
    rig.hub.send([two], to: ipad); rig.flush()
    let t = rig.last(.offer)!.transfer!
    rig.offer(.accepted(transfer: t), from: ipad)
    drain(rig, ipad)
    check(rig.parts.all.count == 2, "the person using the stream: 128 KiB unacknowledged at most (\(rig.parts.all.count) parts)")
    let id = rig.last(.offer)!.files![0].id
    rig.offer(.ack(transfer: t, file: id, offset: 65_536), from: ipad)
    drain(rig, ipad)
    check(rig.parts.all.count == 3, "an ack: one more part (\(rig.parts.all.count))")
    rig.input.at = nil
    rig.offer(.ack(transfer: t, file: id, offset: 131_072), from: ipad)
    drain(rig, ipad)
    check(rig.parts.all.count == 10, "idle at home: 512 KiB unacknowledged (\(rig.parts.all.count) parts)")
    rig.offer(.cancel(transfer: t, reason: .cancelled), from: ipad)
    drain(rig, ipad)
    check(rig.parts.all.count == 10, "the device's cancel: nothing more")
    let away = Rig("away")
    let phone = connection()
    away.context(takers: [phone], away: true, peers: [phone: ("iPhone", true)])
    away.input.at = ProcessInfo.processInfo.systemUptime + 3_600
    away.hub.send([two], to: phone); away.flush()
    away.offer(.accepted(transfer: away.last(.offer)!.transfer!), from: phone)
    drain(away, phone)
    check(away.parts.all.count == 1, "away and in use: 64 KiB (\(away.parts.all.count) part)")
}

do {
    // Not offered: a device that does not take files, an unpaired one, a locked Mac, the switch off, one running, a folder.
    let rig = Rig("not-offered")
    let old = connection(), stranger = connection(), ipad = connection()
    rig.context(takers: [stranger, ipad], peers: [old: ("Old iPad", true), stranger: ("iPhone", false), ipad: ("iPad", true)])
    rig.hub.send([macFiles[2]], to: old); rig.hub.send([macFiles[2]], to: stranger); rig.flush()
    check(rig.sent.isEmpty, "nothing to a device whose hello takes no files, nor to an unpaired one")
    rig.gate.set(.screenLocked)
    rig.hub.send([macFiles[2]], to: ipad); rig.flush()
    check(rig.sent.isEmpty, "nothing while the Mac is locked")
    rig.gate.set(.unlocked)
    rig.context(share: false, takers: [ipad], peers: [ipad: ("iPad", true)])
    rig.hub.send([macFiles[2]], to: ipad); rig.flush()
    check(rig.sent.isEmpty, "nothing with Share files with devices off")
    rig.context(takers: [ipad], peers: [ipad: ("iPad", true)])
    rig.hub.send([src], to: ipad); rig.flush()
    check(rig.sent.isEmpty, "a folder: nothing offered")
    rig.hub.send([src.appendingPathComponent("gone.bin")], to: ipad); rig.flush()
    check(rig.sent.isEmpty, "a file that is not there: nothing offered")
    // Not a regular file: a named pipe would block the hub's queue on its first read, so it is never offered.
    let fifo = src.appendingPathComponent("pipe")
    check(mkfifo(fifo.path, 0o600) == 0, "a named pipe made")
    rig.hub.send([fifo], to: ipad); rig.flush()
    check(rig.sent.isEmpty, "a named pipe: nothing offered")
    unlink(fifo.path)
    rig.hub.send([macFiles[2]], to: ipad); rig.flush()
    rig.hub.send([macFiles[0]], to: ipad); rig.flush()
    check(rig.sent.filter { $0.knownOp == .offer }.count == 1, "a second transfer to a device while one runs: not offered")
    rig.offer(.refused(transfer: rig.last(.offer)!.transfer!, reason: .declined), from: ipad)
    rig.hub.send([macFiles[0]], to: ipad); rig.flush()
    check(rig.sent.filter { $0.knownOp == .offer }.count == 2, "declined: over, the next may go")
    let many = (0...FilePolicy.maxFiles).map { makeFile(src.appendingPathComponent("many"), "f\($0)", Data()) }
    let other = Rig("many")
    let ipad2 = connection()
    other.context(takers: [ipad2], peers: [ipad2: ("iPad", true)])
    other.hub.send(many, to: ipad2); other.flush()
    check(other.sent.isEmpty, "501 files: nothing offered")
    other.hub.send(Array(many.prefix(FilePolicy.maxFiles)), to: ipad2); other.flush()
    check(other.last(.offer)?.files?.count == FilePolicy.maxFiles, "500: offered")
}

do {
    // Stops while the Mac sends: a lock, the device leaving, a done that names fewer files, a file that shrinks.
    let rig = Rig("give-stops")
    var peers: [NWConnection: (String, Bool)] = [:]
    var takers = Set<NWConnection>()
    func fresh() -> NWConnection { let c = connection(); peers[c] = ("iPad", true); takers.insert(c); rig.context(takers: takers, peers: peers); return c }
    func started(_ c: NWConnection, _ url: URL) -> FileTransfer {
        rig.hub.send([url], to: c); rig.flush()
        let o = rig.last(.offer)!
        rig.offer(.accepted(transfer: o.transfer!), from: c)
        return o
    }
    var c = fresh()
    var o = started(c, macFiles[0])
    rig.hub.stopAll(.locked, tellPeer: true); rig.flush()
    check(rig.last(.cancel).map { $0.transfer == o.transfer && $0.reason == "locked" } == true, "the Mac locks: the device told locked")
    let handed = rig.parts.all.count
    drain(rig, c)
    check(rig.parts.all.count == handed, "and nothing more goes")
    c = fresh()
    o = started(c, macFiles[0])
    let sentBefore = rig.sent.count
    rig.hub.stop(connection: ObjectIdentifier(c), .lost, tellPeer: false); rig.flush()
    check(rig.sent.count == sentBefore, "the device left: nothing sent to it")
    c = fresh()
    o = started(c, macFiles[2])
    drain(rig, c)
    rig.offer(.ack(transfer: o.transfer!, file: o.files![0].id, offset: 5), from: c)
    rig.offer(.done(transfer: o.transfer!, kept: [], place: "x"), from: c)
    check(rig.last(.cancel).map { $0.transfer == o.transfer && $0.reason == "damaged" } == true, "a done that names fewer files: damaged")
    c = fresh()
    o = started(c, macFiles[0])
    rig.offer(.ack(transfer: o.transfer!, file: o.files![0].id, offset: 200_000), from: c)
    check(rig.last(.cancel).map { $0.transfer == o.transfer && $0.reason == "damaged" } == true, "an ack past what was sent: damaged")
    c = fresh()
    rig.hub.send([macFiles[0]], to: c); rig.flush()
    o = rig.last(.offer)!
    let partsBefore = rig.parts.all.count
    rig.offer(.accepted(transfer: o.transfer!), from: c, arrived: .screenLocked)
    check(rig.last(.cancel).map { $0.transfer == o.transfer && $0.reason == "locked" } == true && rig.parts.all.count == partsBefore,
          "a device's yes that came while the Mac read locked: nothing goes, the device told locked")
    let shrinking = makeFile(src, "shrinks.bin", Data(count: 200_000))
    c = fresh()
    o = started(c, shrinking)
    let h = try! FileHandle(forWritingTo: shrinking); try! h.truncate(atOffset: 100_000); try! h.close()
    let before = rig.parts.all.count
    drain(rig, c)
    check(rig.last(.cancel).map { $0.transfer == o.transfer && $0.reason == "cantRead" } == true, "a file that shrank: cantRead, the device told")
    // Never a short part: each one the offer's 64 KiB, or the rest of the file it offered (a short read stops it).
    let size = o.files![0].size
    let shrunk = rig.parts.unpacked.suffix(rig.parts.all.count - before + 1)
    check(shrunk.allSatisfy { UInt64($0.bytes.count) == min(65_536, size - $0.offset) && $0.total == size },
          "no short part of a file that shrank: \(shrunk.map { $0.bytes.count })")
}

do {
    // A device's pick: shown (onPick) only where the Mac gives files; answered with the files, asked; refused with words.
    let rig = Rig("pick")
    let ipad = connection(), phone = connection()
    rig.context(gives: true, takers: [ipad, phone], peers: [ipad: ("iPad", true), phone: ("iPhone", true)])
    rig.offer(.pick(transfer: 77), from: ipad)
    check(rig.picks.all.map(\.1) == [77] && rig.picks.all.first?.0 == ObjectIdentifier(ipad), "a pick: the Open panel asked for")
    rig.offer(.pick(transfer: 78), from: phone)
    check(rig.last(.cancel).map { $0.transfer == 78 && $0.reason == "busy" } == true && rig.picks.all.count == 1, "another device's pick while a panel is up: busy")
    rig.hub.pickEnded(ipad, transfer: 77, urls: [macFiles[2]]); rig.flush()
    check(rig.last(.offer).map { $0.transfer == 77 && $0.asked == true && $0.files?.count == 1 } == true, "chosen: offered as the pick's transfer, asked")
    rig.offer(.refused(transfer: 77, reason: .cancelled), from: ipad)
    rig.offer(.pick(transfer: 79), from: ipad)
    check(rig.last(.cancel).map { $0.transfer == 79 && $0.reason == "rate" } == true, "again within 5 s of its last: rate")
    rig.offer(.pick(transfer: 80), from: phone)
    rig.hub.pickEnded(phone, transfer: 80, urls: nil); rig.flush()
    check(rig.last(.cancel).map { $0.transfer == 80 && $0.reason == "nothingChosen" } == true, "nothing chosen: nothingChosen")
    let off = Rig("pick-off")
    let pad = connection()
    off.context(gives: false, takers: [pad], peers: [pad: ("iPad", true)])
    off.offer(.pick(transfer: 5), from: pad)
    check(off.last(.cancel).map { $0.transfer == 5 && $0.reason == "off" } == true && off.picks.all.isEmpty, "a Mac that gives no files: off, no panel")
    let locked = Rig("pick-locked")
    locked.context(gives: true, takers: [pad], peers: [pad: ("iPad", true)])
    locked.offer(.pick(transfer: 6), from: pad, arrived: .screenLocked)
    check(locked.last(.cancel).map { $0.transfer == 6 && $0.reason == "locked" } == true && locked.picks.all.isEmpty, "a pick that came while locked: locked")
    let unpaired = Rig("pick-unpaired")
    unpaired.context(gives: true, takers: [pad], peers: [pad: ("iPad", false)])
    unpaired.offer(.pick(transfer: 7), from: pad)
    check(unpaired.last(.cancel)?.reason == "notPaired" && unpaired.picks.all.isEmpty, "an unpaired device's pick: notPaired")
    let gone = Rig("pick-gone")
    gone.context(gives: true, takers: [pad], peers: [pad: ("iPad", true)])
    gone.offer(.pick(transfer: 8), from: pad)
    gone.hub.stopAll(.locked, tellPeer: true); gone.flush()
    check(gone.last(.cancel).map { $0.transfer == 8 && $0.reason == "locked" } == true, "the Mac locks while the panel is up: the device told")
    gone.hub.pickEnded(pad, transfer: 8, urls: [macFiles[2]]); gone.flush()
    check(gone.last(.offer) == nil, "the panel's late answer offers nothing")
}

do {
    // Where the panel is, told to the device that asked and to no other; a pick ended from the main actor; the panel's time.
    let rig = Rig("pick-shown")
    let closed = PickBox()
    rig.hub.onPickClosed = { id, transfer in closed.add(id, transfer) }
    let pad = connection(), phone = connection()
    rig.context(gives: true, takers: [pad, phone], peers: [pad: ("iPad", true), phone: ("iPhone", true)])
    func said() -> [(FileTransfer, ObjectIdentifier)] { rig.flush(); return rig.box.all.filter { $0.0.knownOp == .picking } }
    rig.hub.pickShown(pad, transfer: 90, inPicture: true)
    check(said().isEmpty, "no pick: nothing said of a panel")
    rig.offer(.pick(transfer: 90), from: pad)
    rig.hub.pickShown(phone, transfer: 90, inPicture: true)
    rig.hub.pickShown(pad, transfer: 91, inPicture: true)
    check(said().isEmpty, "another device, another transfer: nothing said")
    rig.hub.pickShown(pad, transfer: 90, inPicture: true)
    check(said().map(\.0) == [.picking(transfer: 90, inPicture: true)] && said().first?.1 == ObjectIdentifier(pad), "in the picture: the device that asked is told")
    rig.hub.pickShown(pad, transfer: 90, inPicture: false)
    check(said().last?.0 == .picking(transfer: 90, inPicture: false), "on the Mac's own screen: told that")
    rig.hub.endPick(phone, transfer: 90, .nothingChosen); rig.hub.endPick(pad, transfer: 91, .nothingChosen); rig.flush()
    check(rig.last(.cancel) == nil && closed.all.isEmpty, "another device's or another pick ended: this one goes on")
    rig.hub.endPick(pad, transfer: 90, .nothingChosen); rig.flush()
    check(rig.last(.cancel).map { $0.transfer == 90 && $0.reason == "nothingChosen" && $0.message == nil } == true && closed.all.map(\.1) == [90],
          "ended from the main actor: the device told, the panel closed")
    rig.hub.pickShown(pad, transfer: 90, inPicture: true)
    check(said().count == 2, "over: nothing more said of the panel")
    // Its time runs out: a reason of its own, with words for a device from before it.
    let slow = Rig("pick-time")
    let shut = PickBox()
    slow.hub.onPickClosed = { id, transfer in shut.add(id, transfer) }
    slow.hub.panelLimit = 1
    var c = FileHub.Context()
    c.share = true; c.gives = true; c.folder = slow.folder; c.mac = "Mac mini"
    c.peers[ObjectIdentifier(pad)] = FileHub.Peer(name: "iPad", paired: true, takesFiles: true)
    slow.hub.update(c); slow.flush()
    slow.offer(.pick(transfer: 92), from: pad)
    let end = Date().addingTimeInterval(20)
    while Date() < end, slow.last(.cancel) == nil { usleep(50_000) }
    check(slow.last(.cancel).map { $0.transfer == 92 && $0.reason == "tookTooLong"
        && $0.message == "Nobody chose files on Mac mini for 3 minutes, so it stopped asking." } == true, "nobody chose in its time: said so (\(String(describing: slow.last(.cancel))))")
    check(shut.all.map(\.1) == [92], "and the panel closed")
}

// MARK: - Sill's menu: each transfer as it shows it, Stop Transfer, a package zipped, an app refused, a dark pick

/// Waits (up to 20 s) for the hub's offer after a package's zip, made off its queue.
func waitForOffer(_ rig: Rig, count: Int) -> FileTransfer? {
    for _ in 0..<400 {
        let offers = rig.sent.filter { $0.knownOp == .offer }
        if offers.count >= count { return offers.last }
        usleep(50_000)
    }
    return nil
}
do {
    let rig = Rig("menu-give")
    let ipad = connection()
    rig.context(takers: [ipad], peers: [ipad: ("iPad", true)])
    rig.hub.send([macFiles[0]], to: ipad); rig.flush()
    let t = rig.last(.offer)!.transfer!, file = rig.last(.offer)!.files![0].id
    eq(rig.shown.states, [.waiting], "offered: waiting for the device's person")
    check(rig.shown.all.first.map { $0.0 == ObjectIdentifier(ipad) && $0.1.way == .toDevice && $0.1.names == ["Report-final.pdf"]
                                    && $0.1.total == 300_000 && $0.1.device == "iPad" } == true, "its session, way, name, size and device")
    rig.offer(.accepted(transfer: t), from: ipad)
    drain(rig, ipad)
    for p in rig.parts.unpacked {
        rig.offer(.ack(transfer: t, file: p.id, offset: p.offset + UInt64(p.bytes.count)), from: ipad)
        rig.offer(.ack(transfer: t, file: p.id, offset: p.offset + UInt64(p.bytes.count)), from: ipad)   // said twice: no new line
    }
    let percents = rig.shown.all.filter { $0.1.state == .moving }.map(\.1.percent)
    check(percents.first == 0 && percents.last == 100 && percents == percents.sorted() && Set(percents).count == percents.count,
          "accepted at 0%, then each whole percent once, up to 100%: \(percents)")
    check(percents.count == 6, "one line for each part acknowledged, not for each byte: \(percents)")
    rig.offer(.done(transfer: t, kept: ["Report-final.pdf"], place: "Files › Sill"), from: ipad)
    eq(rig.shown.states.last, .done, "done: sent")
    _ = file
    // Declined.
    rig.hub.send([macFiles[2]], to: ipad); rig.flush()
    rig.offer(.refused(transfer: rig.last(.offer)!.transfer!, reason: .declined), from: ipad)
    eq(rig.shown.states.last, .stopped("declined", byPeer: true), "the device's Decline")
    // Stop Transfer, one way: the Mac's sending stops, the device told; a stop the other way touches nothing.
    rig.hub.send([macFiles[0]], to: ipad); rig.flush()
    let t3 = rig.last(.offer)!.transfer!
    rig.offer(.accepted(transfer: t3), from: ipad)
    rig.hub.stop(connection: ObjectIdentifier(ipad), toDevice: false, .cancelled); rig.flush()
    check(rig.last(.cancel) == nil && rig.shown.states.last == .moving, "Stop Transfer from the device stops nothing going to it")
    rig.hub.stop(connection: ObjectIdentifier(ipad), toDevice: true, .cancelled); rig.flush()
    check(rig.last(.cancel).map { $0.transfer == t3 && $0.reason == "cancelled" } == true, "Stop Transfer: the device told, cancelled")
    eq(rig.shown.states.last, .stopped("cancelled", byPeer: false), "and the menu says it stopped on this Mac")
    check(rig.running.all.last?.1 == 0, "nothing runs after Stop Transfer")
    // Not offered: an unpaired device; nothing chosen shows nothing.
    let stranger = connection()
    rig.context(takers: [ipad, stranger], peers: [ipad: ("iPad", true), stranger: ("Phone", false)])
    rig.hub.send([macFiles[2]], to: stranger); rig.flush()
    check(rig.shown.all.last.map { $0.0 == ObjectIdentifier(stranger) && $0.1.state == .stopped("notPaired", byPeer: false) && $0.1.names == ["five.txt"] } == true,
          "not offered: the menu says why")
    let before = rig.shown.all.count
    rig.hub.send([], to: ipad); rig.flush()
    eq(rig.shown.all.count, before, "nothing to send: nothing shown")
}
do {
    // A device's files to the Mac: moving, then received, with the names as kept and the folder.
    let rig = Rig("menu-take")
    let pad = connection()
    rig.context(peers: [pad: ("iPad", true)])
    let data = Data(count: 200_000)
    send(rig, [(1, "a.bin", data)], transfer: 9, from: pad)
    let states = rig.shown.states
    check(states.first == .moving && rig.shown.all.first?.1.percent == 0 && states.last == .done, "receiving from 0%, then received: \(states)")
    check(rig.shown.all.last.map { $0.1.way == .fromDevice && $0.1.names == ["a.bin"] && $0.1.folder?.standardizedFileURL == rig.folder.standardizedFileURL
                                   && $0.1.place == "Downloads › Sill" && $0.1.percent == 100 } == true, "its kept name, folder and place")
    rig.offer(.offer(transfer: 10, files: [.init(id: 1, name: "b.bin", size: 200_000)]), from: pad)
    rig.hub.stop(connection: ObjectIdentifier(pad), toDevice: false, .cancelled); rig.flush()
    check(rig.last(.cancel).map { $0.transfer == 10 && $0.reason == "cancelled" } == true && rig.shown.states.last == .stopped("cancelled", byPeer: false),
          "Stop Transfer from the device: it stops, the device told")
    check(listing(rig.folder) == ["a.bin"] && staged(rig.folder).isEmpty, "the stopped one's partial gone, the kept one stays")
}
do {
    // What the Mac sends: a document saved as a package goes as a .zip named as it; an app or a folder never.
    let pkg = src.appendingPathComponent("Notes.rtfd", isDirectory: true)
    try? fm.createDirectory(at: pkg, withIntermediateDirectories: true)
    try! Data("{\\rtf1 hello}".utf8).write(to: pkg.appendingPathComponent("TXT.rtf"))
    let app = src.appendingPathComponent("Tool.app/Contents/MacOS", isDirectory: true)
    try? fm.createDirectory(at: app, withIntermediateDirectories: true)
    let appURL = src.appendingPathComponent("Tool.app", isDirectory: true)
    eq(FileItems.kind(macFiles[2]), .file, "a file"); eq(FileItems.kind(pkg), .package, "an .rtfd: a package")
    eq(FileItems.kind(appURL), .app, "an .app: an app"); eq(FileItems.kind(src), .folder, "a folder")
    eq(FileItems.kind(src.appendingPathComponent("gone")), .other, "nothing there")
    let rig = Rig("package")
    let ipad = connection()
    rig.context(takers: [ipad], peers: [ipad: ("iPad", true)])
    rig.hub.send([pkg, macFiles[2]], to: ipad)
    guard let offer = waitForOffer(rig, count: 1), let files = offer.files, let t = offer.transfer else { check(false, "the package offered"); exit(1) }
    check(files.map(\.name) == ["Notes.rtfd.zip", "five.txt"] && files[0].size > 22, "the package as Notes.rtfd.zip, beside the file: \(files.map(\.name))")
    let zipRoot = scratch.appendingPathComponent("zips-package", isDirectory: true)
    let zips = { ((try? fm.subpathsOfDirectory(atPath: zipRoot.path)) ?? []).filter { $0.hasSuffix(".zip") } }
    check(zips().count == 1, "its .zip made in Sill's own folder: \(zips()) in \(zipRoot.path)")
    rig.offer(.accepted(transfer: t), from: ipad)
    drain(rig, ipad)
    let first = rig.parts.unpacked.first { $0.id == files[0].id }
    check(first.map { $0.bytes.prefix(2) == Data("PK".utf8) } == true, "a zip archive goes")
    rig.offer(.cancel(transfer: t, reason: .cancelled), from: ipad)
    check(zips().isEmpty, "the .zip gone once the transfer ends: \(zips())")
    rig.hub.send([appURL], to: ipad); rig.flush()
    check(rig.shown.states.last == .stopped("cantRead", byPeer: false) && rig.sent.filter { $0.knownOp == .offer }.count == 1,
          "an app: not offered")
    rig.hub.send([pkg, appURL], to: ipad); rig.flush()
    check(rig.shown.states.last == .stopped("cantRead", byPeer: false) && zips().isEmpty, "a package beside an app: nothing zipped, not offered")
    let locked = Rig("package-locked")
    let pad = connection()
    locked.context(takers: [pad], peers: [pad: ("iPad", false)])
    locked.hub.send([pkg], to: pad); locked.flush()
    let lockedZips = ((try? fm.subpathsOfDirectory(atPath: scratch.appendingPathComponent("zips-package-locked").path)) ?? []).filter { $0.hasSuffix(".zip") }
    check(locked.shown.states.last == .stopped("notPaired", byPeer: false) && lockedZips.isEmpty, "a package the rules refuse: never zipped")
}
do {
    // A device's pick nobody could see (this Mac's screen dark): the device told at once, with the words.
    let rig = Rig("pick-dark")
    let pad = connection()
    rig.context(gives: true, takers: [pad], peers: [pad: ("iPad", true)])
    rig.offer(.pick(transfer: 31), from: pad)
    rig.hub.pickEnded(pad, transfer: 31, urls: nil, reason: .dark, message: "Mac’s screen is dark."); rig.flush()
    check(rig.last(.cancel).map { $0.transfer == 31 && $0.reason == "dark" && $0.message == "Mac’s screen is dark." } == true,
          "a dark pick: dark, with its words")
    check(rig.running.all.last?.1 == 0, "and no panel waits")
}

// MARK: - A person's files to a device go first: the Sill Folder's transfer to it gives way (polish-071)

do {
    let r = Rig("yield")
    let c = NWConnection(host: "127.0.0.1", port: 9, using: .tcp)
    let syncDir = scratch.appendingPathComponent("yield-sync", isDirectory: true)
    try! fm.createDirectory(at: syncDir, withIntermediateDirectories: true)
    try! Data("the folder's".utf8).write(to: syncDir.appendingPathComponent("a.txt"))
    var ctx = FileHub.Context()
    ctx.share = true; ctx.gives = true; ctx.folder = r.folder; ctx.place = "Downloads › Sill"; ctx.sync = true; ctx.syncPlaces = FolderSync.Places.test(syncDir)
    ctx.peers[ObjectIdentifier(c)] = FileHub.Peer(name: "Test iPad", paired: true, takesFiles: true, takesSync: true, key: "yield-key")
    r.hub.update(ctx); r.flush()
    r.offer(.syncList(folder: UUID().uuidString, entries: [], skipped: 0), from: c)
    let syncOffer = r.sent.last { $0.knownOp == .offer && $0.sync == true }
    check(syncOffer?.files?.map(\.name) == ["a.txt"], "the Sill Folder's file offered to the device: \(String(describing: syncOffer))")
    // The device's Get Files meanwhile: taken (the Open panel), never refused because the folder's transfer runs.
    r.offer(.pick(transfer: 77), from: c)
    check(r.picks.all.contains { $0.1 == 77 } && !r.sent.contains { $0.knownOp == .cancel && $0.transfer == 77 },
          "a device's Get Files while the Sill Folder's transfer to it runs: its panel, not busy")
    let mine = scratch.appendingPathComponent("yield-mine.txt")
    try! Data("the person's".utf8).write(to: mine)
    r.hub.send([mine], to: c); r.flush()
    let after = r.sent.drop { $0.transfer != syncOffer?.transfer || $0.knownOp != .offer }.dropFirst()
    check(after.contains { $0.knownOp == .cancel && $0.transfer == syncOffer?.transfer && $0.reason == FileReason.busy.rawValue },
          "the person's Send Files: the Sill Folder's transfer stopped, the device told busy: \(after.map(\.op))")
    let personOffer = after.last { $0.knownOp == .offer }
    check(personOffer != nil && personOffer?.sync == nil && personOffer?.files?.map(\.name) == ["yield-mine.txt"],
          "…and the person's own files offered, not refused: \(String(describing: personOffer))")
    check(!after.contains { $0.knownOp == .cancel && $0.transfer == personOffer?.transfer }, "…never refused busy")
}

// MARK: - A large Sill Folder is read a slice at a time, the hub's other work between (the review of 2026-12-21)

do {
    let r = Rig("read-ahead")
    r.hub.folderSync.slice = 0          // a file a slice
    let c = connection(), other = connection()
    let syncDir = scratch.appendingPathComponent("read-ahead-sync", isDirectory: true)
    try! fm.createDirectory(at: syncDir.appendingPathComponent("In"), withIntermediateDirectories: true)
    let names = ["a.txt", "b.txt", "In/c.txt", "In/d.txt", "locked.txt", "locked2.txt"]
    for n in names { try! Data(n.utf8).write(to: syncDir.appendingPathComponent(n)) }
    for n in names.suffix(2) { chmod(syncDir.appendingPathComponent(n).path, 0o000) }     // never read: passed over, not read for ever
    var slices = 1, ahead = SyncDisk.Ahead()
    let alone = SyncDisk(folder: syncDir)
    while slices < 100, !alone.readAhead(&ahead, depth: SyncPaths.maxDepth, seconds: 0) { slices += 1 }
    check(slices == names.count, "a file a slice at least, those in folders too, each once: \(slices) slices")
    ahead = SyncDisk.Ahead()
    check(!alone.readAhead(&ahead, depth: 1, seconds: 0) && alone.readAhead(&ahead, depth: 1, seconds: 0), "read before: only the two that never read are tried again")
    var device = SyncDisk.Ahead()
    check(SyncDisk(folder: syncDir, useStat: false).readAhead(&device, depth: SyncPaths.maxDepth, seconds: 0), "no cache (the device): nothing to read ahead")
    var ctx = FileHub.Context()
    ctx.share = true; ctx.folder = r.folder; ctx.sync = true; ctx.syncPlaces = FolderSync.Places.test(syncDir)
    ctx.peers[ObjectIdentifier(c)] = FileHub.Peer(name: "Test iPad", paired: true, takesFiles: true, takesSync: true, takesFolders: true, key: "ahead-key")
    ctx.peers[ObjectIdentifier(other)] = FileHub.Peer(name: "Test iPhone", paired: true, takesFiles: true, takesSync: true, takesFolders: true, key: "ahead-other")
    r.hub.update(ctx); r.flush()
    func said(_ to: NWConnection) -> [FileTransfer] { r.flush(); return r.box.all.filter { $0.1 == ObjectIdentifier(to) }.map(\.0) }
    // Everything the hub is given at once: two listings, and a person's file from the first device behind them.
    let list = FileTransfer.syncList(folder: "0123456789abcdef", entries: [], skipped: 0, held: [], depth: SyncPaths.maxDepth)
    r.offer(list, from: c); r.offer(list, from: other)
    check(said(c).first?.knownOp == .syncPlan && said(c).first?.reason == FileReason.busy.rawValue && said(c).first?.steps == nil, "files not read yet: busy, not a plan: \(said(c).map(\.op))")
    check(said(other).first?.reason == FileReason.busy.rawValue, "another device meanwhile: busy too")
    r.offer(.offer(transfer: 5, files: [.init(id: 1, name: "mine.txt", size: 4)]), from: c)
    check(r.last(.answer)?.accept == true, "a person's file is taken while the folder is read")
    let end = Date().addingTimeInterval(10)
    while Date() < end, !(said(c).contains { $0.knownOp == .syncAsk } && said(other).contains { $0.knownOp == .syncAsk }) { usleep(5_000) }
    check(said(c).filter { $0.knownOp == .syncAsk }.count == 1 && said(other).filter { $0.knownOp == .syncAsk }.count == 1, "read: each device asked to list again, once")
    // The next listing (a second after the last) is planned at once, from what was read.
    usleep(1_100_000)
    r.offer(list, from: c)
    let plan = said(c).last { $0.knownOp == .syncPlan }
    check(plan?.reason == nil && plan?.unreadable == 2, "then a plan, the files that cannot be read counted: \(String(describing: plan))")
    check(Set(said(c).last { $0.knownOp == .offer && $0.sync == true }?.files?.map(\.name) ?? []) == Set(names.dropLast(2)), "with every file that reads")
    // A device that leaves while it waits: never asked.
    for n in 0..<4 { try! Data("new \(n)".utf8).write(to: syncDir.appendingPathComponent("new\(n).txt")) }
    r.hub.folderSync.queue.sync { }
    r.offer(list, from: other)
    let asked = said(other).filter { $0.knownOp == .syncAsk }.count
    ctx.peers[ObjectIdentifier(other)] = nil
    r.hub.update(ctx)
    usleep(300_000)
    check(said(other).filter { $0.knownOp == .syncAsk }.count == asked, "a device that left while the folder was read: not asked")
    for n in names.suffix(2) { chmod(syncDir.appendingPathComponent(n).path, 0o644) }
}
do {
    // A listing that waited, and then could not be planned (the folder not read at that moment): its wait is used up, so what
    // comes into the folder later is read a slice at a time again, not in one go at the listing after (the review of 2026-12-25).
    let r = Rig("read-ahead-refused")
    r.hub.folderSync.slice = 0
    let c = connection()
    let syncDir = scratch.appendingPathComponent("read-ahead-refused-sync", isDirectory: true)
    try! fm.createDirectory(at: syncDir, withIntermediateDirectories: true)
    for n in ["a.txt", "b.txt", "c.txt"] { try! Data(n.utf8).write(to: syncDir.appendingPathComponent(n)) }
    var ctx = FileHub.Context()
    ctx.share = true; ctx.folder = r.folder; ctx.sync = true; ctx.syncPlaces = FolderSync.Places.test(syncDir)
    ctx.peers[ObjectIdentifier(c)] = FileHub.Peer(name: "Test iPad", paired: true, takesFiles: true, takesSync: true, takesFolders: true, key: "refused-key")
    r.hub.update(ctx); r.flush()
    func said() -> [FileTransfer] { r.flush(); return r.box.all.filter { $0.1 == ObjectIdentifier(c) }.map(\.0) }
    let list = FileTransfer.syncList(folder: "0123456789abcdef", entries: [], skipped: 0, held: [], depth: SyncPaths.maxDepth)
    r.offer(list, from: c)
    let end = Date().addingTimeInterval(10)
    while Date() < end, !(said().contains { $0.knownOp == .syncAsk }) { usleep(5_000) }
    check(said().first?.reason == FileReason.busy.rawValue && said().contains { $0.knownOp == .syncAsk }, "read first, then asked: \(said().map(\.op))")
    chmod(syncDir.path, 0o000)
    usleep(1_100_000)
    r.offer(list, from: c)
    check(said().last { $0.knownOp == .syncPlan }?.reason == FileReason.cantRead.rawValue, "the folder not read as it lists again: refused, nothing planned")
    chmod(syncDir.path, 0o755)
    for n in 0..<4 { try! Data("later \(n)".utf8).write(to: syncDir.appendingPathComponent("later\(n).txt")) }
    usleep(1_100_000)
    r.offer(list, from: c)
    check(said().last { $0.knownOp == .syncPlan }?.reason == FileReason.busy.rawValue, "the wait was used up: what came since is read a slice at a time again: \(String(describing: said().last { $0.knownOp == .syncPlan }))")
}
do {
    // More items than a listing holds: the listing stops at its limit, and what was read ahead past it stays read. Forgotten at
    // each listing, those files were read again at the next, every 30 s for as long as a device was connected.
    let many = scratch.appendingPathComponent("read-ahead-many", isDirectory: true)
    try! fm.createDirectory(at: many, withIntermediateDirectories: true)
    for n in 0..<(SyncPolicy.maxEntries + 3) { try! Data("\(n)".utf8).write(to: many.appendingPathComponent(String(format: "f%04d.txt", n))) }
    let disk = SyncDisk(folder: many)
    var first = SyncDisk.Ahead(), passes = 0
    while passes < 50, !disk.readAhead(&first, depth: SyncPaths.maxDepth, seconds: 5) { passes += 1 }
    let listed = disk.list(depth: SyncPaths.maxDepth)
    check(passes < 50 && listed.overflow && listed.entries.count == SyncPolicy.maxEntries, "more items than a listing holds: it stops at its limit (\(listed.entries.count))")
    var again = SyncDisk.Ahead()
    check(disk.readAhead(&again, depth: SyncPaths.maxDepth, seconds: 0), "…and what was read ahead past the limit is not read again for the next listing")
}

// MARK: - A device that lists its Sill Folder without end: a listing a second, the newest

do {
    let r = Rig("listings")
    let c = NWConnection(host: "127.0.0.1", port: 9, using: .tcp), other = NWConnection(host: "127.0.0.1", port: 9, using: .tcp)
    let syncDir = scratch.appendingPathComponent("listings-sync", isDirectory: true)
    try! fm.createDirectory(at: syncDir, withIntermediateDirectories: true)
    try! Data("the folder's".utf8).write(to: syncDir.appendingPathComponent("a.txt"))
    var ctx = FileHub.Context()
    ctx.share = true; ctx.folder = r.folder; ctx.sync = true; ctx.syncPlaces = FolderSync.Places.test(syncDir)
    ctx.peers[ObjectIdentifier(c)] = FileHub.Peer(name: "Test iPad", paired: true, takesSync: true, key: "listings-key")
    ctx.peers[ObjectIdentifier(other)] = FileHub.Peer(name: "Test iPhone", paired: true, takesSync: true, key: "listings-other")
    r.hub.update(ctx); r.flush()
    let sha = Base64URL.encode(Data(SHA256.hash(data: Data("the folder's".utf8))))
    func plans(_ from: NWConnection) -> Int { r.flush(); return r.box.all.filter { $0.0.knownOp == .syncPlan && $0.1 == ObjectIdentifier(from) }.count }
    // Both sides the same but for the last listing's one file, which this Mac lacks: it asks for that one.
    let t0 = ProcessInfo.processInfo.systemUptime
    for n in 0..<200 {
        let extra = n == 199 ? [SyncEntry(name: "newest.txt", size: 3, sha256: sha)] : []
        r.offer(.syncList(folder: "0123456789abcdef", entries: [SyncEntry(name: "a.txt", size: 12, sha256: sha)] + extra, skipped: 0), from: c)
    }
    r.offer(.syncList(folder: "fedcba9876543210", entries: [SyncEntry(name: "a.txt", size: 12, sha256: sha)], skipped: 0), from: other)
    if ProcessInfo.processInfo.systemUptime - t0 < 0.9 {
        check(plans(c) == 1 && plans(other) == 1, "200 listings at once: one answered, the others wait; another device's is its own (\(plans(c)), \(plans(other)))")
    }
    let end = Date().addingTimeInterval(5)
    while Date() < end, plans(c) < 2 { usleep(20_000) }
    usleep(1_300_000)
    let answers = r.box.all.filter { $0.0.knownOp == .syncPlan && $0.1 == ObjectIdentifier(c) }.map(\.0)
    check(answers.count == 2 && answers.last?.steps?.map(\.name) == ["newest.txt"], "then one more, a second later, of the newest (\(answers.count): \(String(describing: answers.last?.steps)))")
    // One alone that came too soon: planned too, when its turn comes.
    let planned = plans(other)
    r.offer(.syncList(folder: "fedcba9876543210", entries: [SyncEntry(name: "a.txt", size: 12, sha256: sha)], skipped: 0), from: other)
    r.offer(.syncList(folder: "fedcba9876543210", entries: [SyncEntry(name: "a.txt", size: 12, sha256: sha)], skipped: 0), from: other)
    let soon = Date().addingTimeInterval(5)
    while Date() < soon, plans(other) < planned + 2 { usleep(20_000) }
    check(plans(other) == planned + 2, "a second listing right after the first, alone: planned a second later (\(plans(other) - planned) of 2)")
    usleep(1_100_000)
    // Unpaired while one waits: never planned.
    r.offer(.syncList(folder: "0123456789abcdef", entries: [], skipped: 0), from: other)
    r.offer(.syncList(folder: "0123456789abcdef", entries: [], skipped: 0), from: other)
    let before = r.box.all.count
    ctx.peers[ObjectIdentifier(other)]?.paired = false
    r.hub.update(ctx); r.flush()
    usleep(1_300_000); r.flush()
    check(!r.box.all.dropFirst(before).contains { $0.1 == ObjectIdentifier(other) && $0.0.steps != nil }, "a device unpaired while its listing waits: no plan")
}

// MARK: - The Sill Folder's transfers have a switch of their own, and leave nothing behind (the review of 2026-12-21)

do {
    let r = Rig("own-switch")
    let c = connection(), other = connection()
    let syncDir = scratch.appendingPathComponent("own-switch-sync", isDirectory: true)
    let staging = syncDir.appendingPathComponent(FileStore.stagingName, isDirectory: true)
    try! fm.createDirectory(at: staging, withIntermediateDirectories: true)
    try! Data("the Mac's".utf8).write(to: syncDir.appendingPathComponent("mac.txt"))
    try! Data(count: 1000).write(to: staging.appendingPathComponent("left-by-a-crash"))
    var ctx = FileHub.Context()
    ctx.share = false; ctx.folder = r.folder; ctx.sync = true; ctx.syncPlaces = FolderSync.Places.test(syncDir)
    ctx.peers[ObjectIdentifier(c)] = FileHub.Peer(name: "Test iPad", paired: true, takesFiles: true, takesSync: true, key: "own-key")
    r.hub.update(ctx); r.flush()
    let bytes = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) }), hash = sha(bytes)
    // Share files off, the Sill Folder on: the round asks for the device's file and offers the Mac's.
    r.offer(.syncList(folder: "0123456789abcdef", entries: [SyncEntry(name: "big.bin", size: 200_000, sha256: hash)], skipped: 0), from: c)
    let out = r.sent.last { $0.knownOp == .offer && $0.sync == true }
    check(out?.files?.map(\.name) == ["mac.txt"], "Share files off, the Sill Folder on: its file offered to the device")
    check(staged(syncDir) == ["left-by-a-crash"], "nothing looked into before a file comes")
    r.offer(.syncOffer(transfer: 9, files: [.init(id: 1, name: "big.bin", size: 200_000, sha256: hash)]), from: c)
    check(r.last(.answer)?.accept == true, "and the device's taken")
    check(!staged(syncDir).contains("left-by-a-crash"), "what a crash left half written in the Sill Folder is deleted first: \(staged(syncDir))")
    r.part(1, total: 200_000, offset: 0, bytes.subdata(in: 0..<65_536), from: c)
    check(staged(syncDir).count == 1, "under way: \(staged(syncDir))")
    // Another device joins, then leaves: anything that changes what the coordinator knows.
    ctx.peers[ObjectIdentifier(other)] = FileHub.Peer(name: "Test iPhone", paired: true)
    r.hub.update(ctx); r.flush()
    ctx.peers[ObjectIdentifier(other)] = nil
    r.hub.update(ctx); r.flush()
    check(!r.sent.contains { $0.knownOp == .cancel } && staged(syncDir).count == 1, "another device joined and left: neither transfer stopped: \(r.sent.filter { $0.knownOp == .cancel })")
    var at = 65_536
    while at < bytes.count { let n = min(65_536, bytes.count - at); r.part(1, total: 200_000, offset: UInt64(at), bytes.subdata(in: at..<(at + n)), from: c); at += n }
    r.offer(.end(transfer: 9, file: 1, sha256: hash), from: c)
    r.flush()
    check((try? Data(contentsOf: syncDir.appendingPathComponent("big.bin"))) == bytes, "the device's file whole in the Sill Folder: \(listing(syncDir))")
    // Its own switch still stops it.
    ctx.sync = false
    r.hub.update(ctx); r.flush()
    check(r.sent.contains { $0.knownOp == .cancel && $0.transfer == out?.transfer && $0.reason == FileReason.off.rawValue }, "the Sill Folder's own switch off: its transfer stopped, the device told")
}
do {
    // The other way round: Share files turned off stops a person's transfers both ways, beside the Sill Folder on.
    let r = Rig("own-switch-person")
    let c = connection()
    var ctx = FileHub.Context()
    ctx.share = true; ctx.folder = r.folder; ctx.sync = true
    let syncDir = scratch.appendingPathComponent("own-switch-person-sync", isDirectory: true)
    ctx.syncPlaces = FolderSync.Places.test(syncDir)
    ctx.peers[ObjectIdentifier(c)] = FileHub.Peer(name: "Test iPad", paired: true, takesFiles: true, takesSync: true, key: "own-key-2")
    r.hub.update(ctx); r.flush()
    let mine = scratch.appendingPathComponent("own-mine.txt")
    try! Data("mine".utf8).write(to: mine)
    r.hub.send([mine], to: c); r.flush()
    let toDevice = r.last(.offer)?.transfer
    r.offer(.offer(transfer: 5, files: [.init(id: 1, name: "from.bin", size: 100_000)]), from: c)
    r.part(1, total: 100_000, offset: 0, Data(count: 65_536), from: c)
    check(toDevice != nil && staged(r.folder).count == 1, "a person's files under way both ways")
    ctx.share = false
    r.hub.update(ctx); r.flush()
    let stopped = Set(r.sent.filter { $0.knownOp == .cancel && $0.reason == FileReason.off.rawValue }.compactMap(\.transfer))
    check(stopped == Set([5, toDevice ?? 0]) && staged(r.folder).isEmpty, "Share files off: both stopped, the device told, nothing left: \(stopped)")
}
do {
    // A quit deletes what it stops, in the Sill Folder too; before any sync offer it never looks there.
    let r = Rig("own-quit")
    let c = connection()
    let syncDir = scratch.appendingPathComponent("own-quit-sync", isDirectory: true)
    let staging = syncDir.appendingPathComponent(FileStore.stagingName, isDirectory: true)
    try! fm.createDirectory(at: staging, withIntermediateDirectories: true)
    var ctx = FileHub.Context()
    ctx.share = false; ctx.folder = r.folder; ctx.sync = true; ctx.syncPlaces = FolderSync.Places.test(syncDir)
    ctx.peers[ObjectIdentifier(c)] = FileHub.Peer(name: "Test iPad", paired: true, takesSync: true, key: "own-key-3")
    r.hub.update(ctx); r.flush()
    let hash = sha(Data(count: 100_000))
    r.offer(.syncList(folder: "0123456789abcdef", entries: [SyncEntry(name: "q.bin", size: 100_000, sha256: hash)], skipped: 0), from: c)
    r.offer(.syncOffer(transfer: 3, files: [.init(id: 1, name: "q.bin", size: 100_000, sha256: hash)]), from: c)
    r.part(1, total: 100_000, offset: 0, Data(count: 65_536), from: c)
    try! Data(count: 10).write(to: staging.appendingPathComponent("stray"))
    check(staged(syncDir).count == 2, "a file of the Sill Folder's under way, and a stray one: \(staged(syncDir))")
    // A second device's file, taken while the first's comes: the folder was looked at already.
    let second = connection()
    ctx.peers[ObjectIdentifier(second)] = FileHub.Peer(name: "Test iPhone", paired: true, takesSync: true, key: "own-key-4")
    r.hub.update(ctx); r.flush()
    r.offer(.syncList(folder: "fedcba9876543210", entries: [SyncEntry(name: "w.bin", size: 100_000, sha256: hash)], skipped: 0), from: second)
    r.offer(.syncOffer(transfer: 4, files: [.init(id: 1, name: "w.bin", size: 100_000, sha256: hash)]), from: second)
    check(r.sent.last { $0.knownOp == .answer && $0.transfer == 4 }?.accept == true, "a second device's file taken beside it")
    check(staged(syncDir).contains("stray"), "deleted once a launch, never while files come")
    r.hub.quit()
    check(staged(syncDir).isEmpty, "a quit: nothing left in the Sill Folder's staging folder: \(staged(syncDir))")
}

// MARK: - Two devices: what one changes, the other is told of (2026-12-30)

do {
    let r = Rig("two-devices")
    let pad = connection(), phone = connection()
    let syncDir = scratch.appendingPathComponent("two-devices-sync", isDirectory: true)
    try! fm.createDirectory(at: syncDir, withIntermediateDirectories: true)
    for n in ["a.txt", "b.txt"] { try! Data(n.utf8).write(to: syncDir.appendingPathComponent(n)) }
    func entry(_ n: String) -> SyncEntry { SyncEntry(name: n, size: UInt64(n.utf8.count), sha256: sha(Data(n.utf8))) }
    var ctx = FileHub.Context()
    ctx.folder = r.folder; ctx.sync = true; ctx.syncPlaces = FolderSync.Places.test(syncDir)
    ctx.peers[ObjectIdentifier(pad)] = FileHub.Peer(name: "Test iPad", paired: true, takesSync: true, key: "two-pad")
    ctx.peers[ObjectIdentifier(phone)] = FileHub.Peer(name: "Test iPhone", paired: true, takesSync: true, key: "two-phone")
    r.hub.update(ctx); r.flush()
    r.hub.queue.sync { r.hub.folderSync.lookEvery = 0.3 }
    func asks(_ c: NWConnection) -> Int { r.flush(); return r.box.all.filter { $0.0.knownOp == .syncAsk && $0.1 == ObjectIdentifier(c) }.count }
    func list(_ names: [String], from c: NWConnection) {
        usleep(1_050_000)       // SyncPolicy.listSpacing
        r.offer(.syncList(folder: c === pad ? "0123456789abcdef" : "fedcba9876543210", entries: names.map(entry), skipped: 0), from: c)
    }
    /// Whether `c` is asked within two seconds (seven looks), and how often by then.
    func asked(_ c: NWConnection, since n: Int) -> Int { usleep(2_000_000); return asks(c) - n }
    list(["a.txt", "b.txt"], from: pad); list(["a.txt", "b.txt"], from: phone)
    let still = (asks(pad), asks(phone))
    usleep(1_500_000)
    check(asks(pad) == still.0 && asks(phone) == still.1, "nothing changed: nobody asked")
    // Deleted on the iPad: the Mac's own copy goes as it plans, and the iPhone hears of it.
    var before = asks(phone)
    list(["b.txt"], from: pad)
    check(!fm.fileExists(atPath: syncDir.appendingPathComponent("a.txt").path), "deleted on the iPad: gone here")
    eq(asked(phone, since: before), 1, "and the iPhone asked to list, once")
    list(["a.txt", "b.txt"], from: phone)
    check(r.last(.syncPlan)?.steps?.map(\.op) == ["remove"], "which deletes it there: \(String(describing: r.last(.syncPlan)?.steps))")
    list(["b.txt"], from: phone); list(["b.txt"], from: pad)
    // Added on the iPad, which lists again as soon as it is here, before any look.
    before = asks(phone)
    r.hub.queue.sync { }
    list(["b.txt", "new.txt"], from: pad)
    r.offer(.syncOffer(transfer: 11, files: [.init(id: 1, name: "new.txt", size: 7, sha256: sha(Data("new.txt".utf8)))]), from: pad)
    r.part(1, total: 7, offset: 0, Data("new.txt".utf8), from: pad)
    r.offer(.end(transfer: 11, file: 1, sha256: sha(Data("new.txt".utf8))), from: pad)
    check(fm.fileExists(atPath: syncDir.appendingPathComponent("new.txt").path), "added on the iPad: here: \(listing(syncDir))")
    list(["b.txt", "new.txt"], from: pad)
    check(asked(phone, since: before) >= 1, "and the iPhone asked to list")
    list(["b.txt"], from: phone)
    check(r.sent.last { $0.knownOp == .offer }?.files?.map(\.name) == ["new.txt"], "which gets it")
    // Changed on the Mac: both asked.
    let was = (asks(pad), asks(phone))
    try! Data("on the Mac".utf8).write(to: syncDir.appendingPathComponent("mac.txt"))
    usleep(1_500_000)
    check(asks(pad) == was.0 + 1, "changed on the Mac: the iPad asked, once (\(asks(pad) - was.0))")
    r.offer(.refused(transfer: r.sent.last { $0.knownOp == .offer }!.transfer!, reason: .busy), from: phone)
    check(asks(phone) == was.1 + 1, "the iPhone at the end of its round (\(asks(phone) - was.1))")
}

print("file-hub: \(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
