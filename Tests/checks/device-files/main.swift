import Foundation
import Network
import CryptoKit

// DeviceFiles with SessionLink's uplink ledger (the device's sender and receiver) against the Mac's own FileHub (its
// receiver and sender), over loopback: a stand-in Mac listens on 127.0.0.1, reads each connection as StreamServer does (a header, then its
// payload), hands kinds 34 and 49 to a real FileHub as `onFileMessage` does and writes the hub's kind 49s back, and
// records every message it read, in order. The device dials it, reads the Mac's messages with its own MessageReader
// and hands kind 49 to DeviceFiles, as StreamClient does. Files go into a scratch folder of the check's own
// (under .build/checks/device-files: `scratch` below), never ~/Downloads; nothing else of the host runs. Every wait waits for
// what it needs, with a generous limit, never a fixed sleep that a slow machine could overrun, but where a check
// is that nothing happens (a hold, a cancel), which it watches for a while.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
let fm = FileManager.default
/// The run's scratch folder: the one module.py gives it (SILL_CHECK_SCRATCH), which it removes however the run ends (a
/// crash or its time limit too), else .build/checks/device-files/scratch-<pid> for a binary run by hand. Removed here at
/// every exit (`exit` skips a `defer` at the top level, which left one of them behind each run until 2026-11-19).
let scratch = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SILL_CHECK_SCRATCH"]
                  ?? fm.currentDirectoryPath + "/.build/checks/device-files/scratch-\(getpid())", isDirectory: true)
try? fm.removeItem(at: scratch)
try! fm.createDirectory(at: scratch, withIntermediateDirectories: true)
atexit { try? FileManager.default.removeItem(at: scratch) }
func now() -> Double { ProcessInfo.processInfo.systemUptime }
// A whole run takes seconds; one that stalls everywhere (a mutant) fails here, well before module.py's 300 s limit.
Thread.detachNewThread {
    sleep(200)
    print("FAIL: the check ran past 200 s: \(checks - failures)/\(checks) checks passed by then")
    exit(1)
}
func waitFor(_ limit: Double, _ ok: () -> Bool) -> Bool {
    let end = now() + limit
    while now() < end { if ok() { return true }; usleep(2_000) }
    return ok()
}
func listing(_ url: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: url.path)) ?? []).filter { $0 != FileStore.stagingName }.sorted() }
func staged(_ url: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: url.appendingPathComponent(FileStore.stagingName).path)) ?? []).sorted() }
func randomData(_ n: Int) -> Data {
    var d = Data(count: n)
    d.withUnsafeMutableBytes { p in if let b = p.baseAddress, n > 0 { arc4random_buf(b, n) } }
    return d
}
func make(_ folder: URL, _ name: String, _ size: Int) -> URL {
    try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(name)
    try! randomData(size).write(to: url)
    return url
}
/// A numbered input message (kind 8), as SessionLink counts one.
func input(_ n: Int) -> Data {
    var p = Data(); p.appendBigEndian(UInt32(n))
    return StreamMessage(kind: .input, timestamp: 0, isKeyframe: false, payload: p).serialized()
}

/// The stand-in Mac: a listener on loopback, each connection read as StreamServer reads it, files to a real FileHub.
final class Mac {
    let listener: NWListener
    let hub: FileHub
    let gate = LockGate()
    let folder: URL
    let queue = DispatchQueue(label: "mac")
    private let lock = NSLock()
    private var conns: [NWConnection] = []
    /// Every message read, in order: its kind, its payload's size, the connection's number, when.
    private var read: [(kind: StreamMessageKind, size: Int, conn: Int, at: Double)] = []
    var share = true
    var paired = true
    /// The Sill Folder on, in this folder (a test host's SILL_TEST_SYNC_DIR), for a device whose hello says sync.
    var sync: URL?
    /// Its hello said `sync` 2: folders inside it too.
    var folders = false
    /// The device's hello takes files from the Mac (Hello.files), and the Mac gives files to a device that asks.
    var takes = true
    var gives = true
    /// A slow Mac: each part holds its reading this long (microseconds), so a transfer lasts.
    var partDelay: useconds_t = 0
    /// Called as each part is read, before the device can hear of it. Set before a transfer.
    var onPart: (() -> Void)?
    /// A slow link from the Mac: the room after each of its parts comes this much later (seconds), so a transfer
    /// to the device lasts.
    var roomDelay = 0.0
    /// The device's picks the hub passed on (onPick): its connection and its transfer.
    private var pickList: [(ObjectIdentifier, UInt32)] = []
    var picks: [(ObjectIdentifier, UInt32)] { lock.lock(); defer { lock.unlock() }; return pickList }
    /// The Mac's parts handed to a connection.
    private(set) var partsSent = 0
    /// The parts from a device the Mac may still read, and the rooms after its own parts it may still give: a part or
    /// a room beyond them waits until the check allows more, so a transfer cannot end while the check still needs it
    /// running (for a Cancel, a lock, a hold, a move), however slow or fast its runner.
    let parts = Allowance()
    let rooms = Allowance()
    /// The transfers the hub runs (its `onRunning`): 0 once it has let a stopped or finished one go.
    private var hubRunning = 0
    var hubIdle: Bool { lock.lock(); defer { lock.unlock() }; return hubRunning == 0 }

    init(_ name: String) {
        folder = scratch.appendingPathComponent(name, isDirectory: true)
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: 0)
        listener = try! NWListener(using: params)
        let ref = HubRef()
        hub = FileHub(gate: gate, folder: folder, send: { t, c in
            guard let payload = t.payload else { return }
            c.send(content: StreamMessage(kind: .fileTransfer, timestamp: 0, isKeyframe: false, payload: payload).serialized(),
                   completion: .contentProcessed { _ in })
        }, sendPart: { data, c in
            // As StreamServer's slot: the part handed to the connection, then the hub told there is room.
            ref.mac?.countPart()
            c.send(content: data, completion: .contentProcessed { _ in })
            ref.mac?.giveRoom(c)
        })
        ref.mac = self
        hub.onRunning = { [weak self] n in
            guard let self else { return }
            self.lock.lock(); self.hubRunning = n; self.lock.unlock()
        }
        hub.onPick = { [weak self] id, transfer in
            guard let self else { return }
            self.lock.lock(); self.pickList.append((id, transfer)); self.lock.unlock()
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        // Weak: on a slow machine a connection may be told of once its scene is over and this stand-in is gone (`unowned`
        // crashed the check there, on GitHub's run of #713).
        listener.newConnectionHandler = { [weak self] c in if let self { self.accept(c) } else { c.cancel() } }
        listener.start(queue: queue)
        ready.wait()
    }

    func countPart() { lock.lock(); partsSent += 1; lock.unlock() }
    /// The room after one of the Mac's parts (StreamServer's slot): once `rooms` allows it, `roomDelay` later.
    func giveRoom(_ c: NWConnection) {
        guard rooms.take() else {
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.001) { [weak self] in self?.giveRoom(c) }
            return
        }
        if roomDelay > 0 { DispatchQueue.global().asyncAfter(deadline: .now() + roomDelay) { [weak self] in self?.hub.room(c) } }
        else { hub.room(c) }
    }
    var port: NWEndpoint.Port { listener.port! }
    var connections: [NWConnection] { lock.lock(); defer { lock.unlock() }; return conns }
    var messages: [(kind: StreamMessageKind, size: Int, conn: Int, at: Double)] { lock.lock(); defer { lock.unlock() }; return read }
    func count(_ kind: StreamMessageKind) -> Int { messages.filter { $0.kind == kind }.count }

    /// The hub's context as the coordinator pushes it: the switch, the folder, each connection's name and pairing.
    func pushContext() {
        var c = FileHub.Context()
        c.share = share; c.gives = gives; c.folder = folder; c.place = "Downloads › Sill"
        if let sync { c.sync = true; c.syncPlaces = FolderSync.Places.test(sync) }
        for conn in connections {
            c.peers[ObjectIdentifier(conn)] = FileHub.Peer(name: "Test iPad", paired: paired, takesFiles: takes, takesSync: sync != nil,
                                                           takesFolders: folders, key: sync == nil ? nil : "check-key")
        }
        hub.update(c)
        hub.queue.sync {}
    }

    private func accept(_ c: NWConnection) {
        lock.lock(); conns.append(c); let n = conns.count; lock.unlock()
        pushContext()
        c.start(queue: queue)
        readHeader(c, n)
    }

    private func readHeader(_ c: NWConnection, _ n: Int) {
        c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { [weak self] data, _, done, error in
            guard let self, let data, let h = StreamMessage.parseHeader(data) else { return }
            guard h.payloadLength > 0 else { self.got(h, Data(), c, n); if !done, error == nil { self.readHeader(c, n) }; return }
            c.receive(minimumIncompleteLength: h.payloadLength, maximumLength: h.payloadLength) { payload, _, done2, error2 in
                guard let payload, payload.count == h.payloadLength else { return }
                self.got(h, payload, c, n)
                if !done2, error2 == nil { self.readHeader(c, n) }
            }
        }
    }

    private func got(_ h: StreamHeader, _ payload: Data, _ c: NWConnection, _ n: Int) {
        lock.lock(); read.append((h.kind, payload.count, n, now())); lock.unlock()
        if h.kind == .fileChunk { onPart?() }
        if h.kind == .fileChunk { while !parts.take() { usleep(200) } }
        if h.kind == .fileChunk, partDelay > 0 { usleep(partDelay) }
        if h.kind == .fileChunk || h.kind == .fileTransfer {
            hub.received(StreamMessage(kind: h.kind, timestamp: h.timestamp, isKeyframe: h.isKeyframe, payload: payload), from: c,
                         arrived: .unlocked) {}
        }
    }

    func stop() {
        for c in connections { c.cancel() }
        listener.cancel()
    }
}

final class HubRef { weak var mac: Mac? }

/// How many more of something the stand-in may do; nil: no limit.
final class Allowance {
    private let lock = NSLock()
    private var left: Int?
    func set(_ n: Int?) { lock.lock(); left = n; lock.unlock() }
    func add(_ n: Int) { lock.lock(); left = (left ?? 0) + n; lock.unlock() }
    func take() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let n = left else { return true }
        guard n > 0 else { return false }
        left = n - 1
        return true
    }
}

/// The device: a SessionLink and its DeviceFiles, a connection to the stand-in read by MessageReader.
final class Device {
    let link = SessionLink()
    let files: DeviceFiles
    let queue = DispatchQueue(label: "device.net")
    private let lock = NSLock()
    private var shots: [OutgoingFiles] = []
    private var inShots: [IncomingFiles] = []
    /// What the Sill Folder's sync said it did (SyncNotices), its files on their way, and how often it found nothing to do.
    private var did: [SyncNotices.Event] = []
    private var moved: [SyncNotices.Moving?] = []
    private var rests = 0
    /// What the Settings line goes by (DeviceFiles.SyncStatus), the newest.
    private var status: DeviceFiles.SyncStatus?
    var syncStatus: DeviceFiles.SyncStatus? { lock.lock(); defer { lock.unlock() }; return status }
    private var readers: [MessageReader] = []
    var connection: NWConnection!
    /// This device's Documents and its staging folder (DeviceInbox), in the check's scratch folder.
    let docs: URL
    let staging: URL

    /// `staging`: another window's of the same app, whose staging folder is this one's too.
    init(_ mac: Mac, askBefore: Bool = true, sync: URL? = nil, depth: Int = 1, staging shared: URL? = nil) {
        docs = mac.folder.appendingPathComponent("device-docs", isDirectory: true)
        staging = shared ?? mac.folder.appendingPathComponent("device-incoming", isDirectory: true)
        let docs = self.docs
        // The Sill Folder always in the check's own scratch folder, never the app's Documents.
        files = DeviceFiles(link: link, inbox: DeviceInbox(staging: staging, folder: { docs.appendingPathComponent(DeviceFilesCopy.folderName(mac: $0)) }),
                            syncFolder: sync ?? docs.appendingPathComponent("Sill Folder", isDirectory: true),
                            syncRemoved: docs.appendingPathComponent("Removed from Sill Folder", isDirectory: true))
        self.syncOn = sync != nil
        if sync == nil { files.update(DeviceFiles.Context(askBefore: askBefore, mac: "Mac mini")) }
        files.onSnapshot = { [weak self] s in self?.record(s) }
        files.onIncoming = { [weak self] s in self?.recordIn(s) }
        files.onSync = { [weak self] s in self?.keep { $0.status = s } }
        files.onSyncEvents = { [weak self] e in self?.keep { $0.did += e } }
        files.onSyncMoving = { [weak self] m in self?.keep { $0.moved.append(m) } }
        files.onSyncSettled = { [weak self] in self?.keep { $0.rests += 1 } }
        connection = dial(mac) { [link] in link.connection = $0; link.prove($0, true) }      // a Mac this device paired with (MacTrust)
        check(waitFor(10) { mac.connections.count >= 1 }, "the stand-in Mac took the device's connection: \(String(describing: connection.state))")
        // Both switches on once connected (SyncPolicy.deviceSyncs): the folder lists at once.
        if syncOn { files.update(DeviceFiles.Context(askBefore: askBefore, mac: "Mac mini", syncOn: true, syncs: true, syncDepth: depth)) }
    }
    private let syncOn: Bool
    private func keep(_ f: (Device) -> Void) { lock.lock(); f(self); lock.unlock() }
    var events: [SyncNotices.Event] { lock.lock(); defer { lock.unlock() }; return did }
    var movings: [SyncNotices.Moving?] { lock.lock(); defer { lock.unlock() }; return moved }
    var settled: Int { lock.lock(); defer { lock.unlock() }; return rests }
    func forgetEvents() { lock.lock(); did = []; moved = []; lock.unlock() }

    /// A connection to the stand-in, `adopt` making it the session's (or handing over to it) before its reader starts.
    /// The reader asks SessionLink whether it still reads before its first read and stops for good at a no, so a reader
    /// started before its connection was the session's never read a word: on a busy runner it could start first, and
    /// the device never heard the Mac's answer (offering for a minute, then noAnswer: CI on main at 4613b3ae).
    func dial(_ mac: Mac, adopt: (NWConnection) -> Void) -> NWConnection {
        let c = NWConnection(host: "127.0.0.1", port: mac.port, using: .tcp)
        let reader = MessageReader(connection: c, stillReads: { [weak self] in self?.link.reads(c) ?? false }, onBytes: { _ in },
                                   onMessage: { [weak self] h, p in
                                       if h.kind == .fileChunk { self?.files.receivedPart(p, from: c); return }
                                       guard h.kind == .fileTransfer, let t = FileTransfer.parse(p) else { return }
                                       self?.files.received(t, from: c)
                                   }, onEnd: { _ in })
        readers.append(reader)
        let ready = DispatchSemaphore(value: 0)
        c.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        c.start(queue: queue)
        check(ready.wait(timeout: .now() + 10) == .success, "the device's connection ready: \(c.state)")
        adopt(c)
        queue.async { reader.start() }
        return c
    }

    private func record(_ s: OutgoingFiles) { lock.lock(); shots.append(s); lock.unlock() }
    private func recordIn(_ s: IncomingFiles) { lock.lock(); inShots.append(s); lock.unlock() }
    var incoming: [IncomingFiles] { lock.lock(); defer { lock.unlock() }; return inShots }
    var lastIn: IncomingFiles? { incoming.last }
    /// The transfer from the Mac's end, waited for.
    func inEnd(_ limit: Double = 60) -> IncomingFiles? {
        _ = waitFor(limit) { lastIn?.isOver == true }
        return lastIn
    }
    /// The Mac's folder in this device's Documents.
    var fromMac: URL { docs.appendingPathComponent("From Mac mini") }
    var snapshots: [OutgoingFiles] { lock.lock(); defer { lock.unlock() }; return shots }
    var last: OutgoingFiles? { snapshots.last }
    /// The transfer's end (done or stopped), waited for.
    func end(_ limit: Double = 60) -> OutgoingFiles? {
        _ = waitFor(limit) { last?.isOver == true }
        return last
    }
    func send(_ sources: [DeviceFiles.Source]) { files.send(sources, on: connection) }
    /// The running transfer's bytes acknowledged, from its sender. Not the last snapshot's: a snapshot goes out at most
    /// every 0.1 s and the clock's look publishes only a count it has not stored yet, so acknowledgements that came in a
    /// burst and then stopped (the stand-in holding its parts) may never show in one.
    var acked: UInt64 { files.progress?.acked ?? 0 }
    func stop() { connection.cancel() }
}

/// The largest unacknowledged share seen until `finish`: looked at as the Mac reads each part, so as often as there are parts
/// however fast or slow the machine. (Until 2026-12-27 by a clock, every millisecond: a slow runner gave it 10 looks in all.)
final class InFlight {
    private let mac: Mac
    private let lock = NSLock()
    private var most: UInt64 = 0
    private var samples = 0
    init(_ d: Device, _ mac: Mac) {
        self.mac = mac
        mac.onPart = { [weak self, weak d] in
            guard let self, let p = d?.files.progress else { return }
            self.lock.lock(); self.most = max(self.most, p.sent - p.acked); self.samples += 1; self.lock.unlock()
        }
    }
    /// The transfer is over, so no part is being read.
    func finish() -> (most: UInt64, samples: Int) { mac.queue.sync { mac.onPart = nil }; lock.lock(); defer { lock.unlock() }; return (most, samples) }
}

func phases(_ d: Device) -> [String] {
    var out: [String] = []
    for s in d.snapshots {
        let p: String
        switch s.phase {
        case .preparing: p = "preparing"
        case .offering: p = "offering"
        case .sending: p = "sending"
        case .finishing: p = "finishing"
        case .done: p = "done"
        case .stopped(let r, _, let byPeer, _): p = "stopped:\(r)\(byPeer ? ":peer" : "")"
        }
        if out.last != p { out.append(p) }
    }
    return out
}
/// What a transfer that is not under way was doing, for a FAIL line: the device's phases, what the Mac read.
func why(_ d: Device, _ m: Mac) -> String {
    let read = m.messages
    return "phases \(phases(d)), acked \(d.acked), the Mac read \(read.filter { $0.kind == .fileTransfer }.count) kind 49 and "
        + "\(read.filter { $0.kind == .fileChunk }.count) kind 34 on \(m.connections.count) connection(s), its hub idle: \(m.hubIdle)"
}
func stopped(_ s: OutgoingFiles?) -> (reason: String, byPeer: Bool, name: String?)? {
    if case .stopped(let r, _, let byPeer, let name)? = s?.phase { return (r, byPeer, name) }
    return nil
}

// MARK: - The ledger, on its own

do {
    var l = UplinkLedger()
    let oa = NSObject(), ob = NSObject()   // kept alive: two identifiers that differ
    let a = ObjectIdentifier(oa), b = ObjectIdentifier(ob)
    check(l.pending(for: a) == 0 && UplinkLedger.filesMayGo(pending: 0, fenced: false, held: false), "nothing handed: a file may go")
    let e1 = l.handed(100, .first, to: a)
    check(l.pending(for: a) == 100 && l.pending(.first, for: a) == 100 && l.pending(.files, for: a) == 0, "an input counted on its lane")
    check(!UplinkLedger.filesMayGo(pending: l.pending(for: a), fenced: false, held: false), "the connection holds an input: no file")
    check(UplinkLedger.filesMayGo(pending: 0, fenced: false, held: false) && !UplinkLedger.filesMayGo(pending: 0, fenced: true, held: false)
          && !UplinkLedger.filesMayGo(pending: 0, fenced: false, held: true), "a fence or a hold: no file, whatever is pending")
    l.wantRoom()
    check(l.taken(100, .first, epoch: e1) && l.pending(for: a) == 0, "taken: room, said once")
    check(!l.taken(0, .first, epoch: e1), "and only once")
    let e2 = l.handed(65_572, .files, to: a)
    check(e2 == e1, "the same connection, the same epoch")
    let e3 = l.handed(10, .first, to: b)
    check(e3 == e2 + 1 && l.pending(for: b) == 10 && l.pending(for: a) == 0, "another connection: counted afresh, the old one not")
    l.wantRoom()
    check(!l.taken(65_572, .files, epoch: e2) && l.pending(for: b) == 10, "a completion from the old connection counts nothing")
    check(l.taken(10, .first, epoch: e3), "the new one's: room")
    _ = l.handed(5, .files, to: b)
    check(!l.taken(500, .files, epoch: e3 - 1) && l.pending(.files, for: b) == 5, "an earlier epoch never counts off")
    l.wantRoom()
    _ = l.handed(3, .first, to: b)
    check(!l.taken(5, .files, epoch: e3), "room only once nothing is left: an input still pending")
    check(l.taken(3, .first, epoch: e3) && l.total == 0, "then room")
}

// MARK: - Files kept whole, within the window

do {
    let mac = Mac("whole")
    let dev = Device(mac)
    let src = scratch.appendingPathComponent("src-whole")
    let sizes = [("empty.txt", 0), ("one.bin", 1), ("chunk.bin", 65_536), ("chunk-plus-one.bin", 65_537), ("three.bin", 3_000_000),
                 ("twenty.bin", 20_000_000)]
    let urls = sizes.map { make(src, $0.0, $0.1) }
    dev.files.windowOverride = 128 * 1024
    let flight = InFlight(dev, mac)
    let began = now()
    dev.send(zip(sizes, urls).map { DeviceFiles.Source(url: $1, name: $0.0) })
    let end = dev.end()
    let seen = flight.finish()
    let took = now() - began
    if case .done(let t)? = end?.phase {
        check(t.kept == sizes.map(\.0) && t.place == "Downloads › Sill", "done with every name as kept, in order: \(t.kept ?? [])")
    } else {
        check(false, "the transfer is done: \(String(describing: end?.phase))")
    }
    check(listing(mac.folder) == sizes.map(\.0).sorted(), "every file kept: \(listing(mac.folder))")
    check(zip(sizes, urls).allSatisfy { (try? Data(contentsOf: mac.folder.appendingPathComponent($0.0))) == (try? Data(contentsOf: $1)) },
          "each byte for byte its source")
    check(staged(mac.folder).isEmpty, "nothing left in the staging folder")
    // Looked at at every part: 1 of one.bin's, 1, 2, 46 and 306 of the others'.
    check(seen.most <= 128 * 1024 && seen.samples == 356, "never more than the window unacknowledged: at most \(seen.most) bytes in \(seen.samples) samples")
    check(end?.acked == end?.total && end?.total == UInt64(sizes.map(\.1).reduce(0, +)) && end?.fraction == 1, "every byte acknowledged")
    check(phases(dev) == ["preparing", "offering", "sending", "finishing", "done"], "its phases: \(phases(dev))")
    let parts = mac.messages.filter { $0.kind == .fileChunk }
    check(parts.allSatisfy { $0.size <= FileFlow.chunkBytes + FileChunk.headerBytes }, "no part over 64 KiB")
    check(mac.count(.fileTransfer) == 1 + sizes.count, "one offer and one end a file, nothing else: \(mac.count(.fileTransfer))")
    print(String(format: "whole: %.1f MB in %.2f s (%.0f MB/s), at most %d bytes unacknowledged", Double(end?.total ?? 0) / 1e6, took,
                 Double(end?.total ?? 0) / 1e6 / max(took, 0.001), seen.most))
    // A second transfer on the same session, one part at a time (a window smaller than a part).
    dev.files.windowOverride = 1
    let flight1 = InFlight(dev, mac)
    let small = make(src, "five.bin", 5_000_000)
    dev.send([DeviceFiles.Source(url: small, name: "five.bin")])
    _ = waitFor(60) { dev.snapshots.filter { $0.isOver }.count == 2 }
    let seen1 = flight1.finish()
    if case .done? = dev.last?.phase {} else { check(false, "the second transfer is done: \(String(describing: dev.last?.phase))") }
    check((try? Data(contentsOf: mac.folder.appendingPathComponent("five.bin"))) == (try? Data(contentsOf: small)), "kept whole")
    check(seen1.most <= UInt64(FileFlow.chunkBytes) && seen1.samples == 77, "a window under a part: one part at a time (\(seen1.most) in \(seen1.samples) looks)")
    dev.stop(); mac.stop()
}

// MARK: - The person's Cancel, the Mac's stop, a refusal

do {
    let mac = Mac("cancel")
    let dev = Device(mac)
    let src = scratch.appendingPathComponent("src-cancel")
    let big = make(src, "big.bin", 40_000_000)
    dev.files.windowOverride = 64 * 1024
    mac.parts.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    dev.send([DeviceFiles.Source(url: big, name: "big.bin")])
    check(waitFor(60) { dev.acked >= 1_000_000 }, "under way: \(why(dev, mac))")
    dev.files.cancel()
    let end = dev.end(10)
    mac.parts.set(nil)
    check(stopped(end).map { $0.reason == "cancelled" && !$0.byPeer } == true, "the person's Cancel: stopped cancelled: \(String(describing: end?.phase))")
    _ = waitFor(5) { mac.messages.last?.kind == .fileTransfer }
    usleep(300_000)
    let msgs = mac.messages
    let at = msgs.lastIndex { $0.kind == .fileTransfer }
    check(at != nil && msgs[(at! + 1)...].allSatisfy { $0.kind != .fileChunk }, "nothing of the file after the cancel")
    mac.hub.queue.sync {}
    check(listing(mac.folder).isEmpty && staged(mac.folder).isEmpty, "the Mac kept nothing and deleted its partial")
    // The Mac stops the next one (it locked).
    mac.parts.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    dev.send([DeviceFiles.Source(url: big, name: "big.bin")])
    check(waitFor(60) { dev.last?.phase == .sending && dev.acked >= 500_000 }, "the next one under way: \(why(dev, mac))")
    mac.hub.stopAll(.locked, tellPeer: true)
    let locked = dev.end(10)
    mac.parts.set(nil)
    check(stopped(locked).map { $0.reason == "locked" && $0.byPeer } == true, "the Mac locked: stopped locked, by the Mac: \(String(describing: locked?.phase))")
    mac.hub.queue.sync {}
    check(staged(mac.folder).isEmpty, "its partial deleted")
    // Refusals: the switch off, then a session no longer paired.
    mac.share = false; mac.pushContext()
    let n = dev.snapshots.count
    dev.send([DeviceFiles.Source(url: make(src, "a.txt", 10), name: "a.txt")])
    _ = waitFor(10) { dev.snapshots.count > n && dev.last?.isOver == true }
    check(stopped(dev.last).map { $0.reason == "off" && $0.byPeer } == true, "the switch off: refused off: \(String(describing: dev.last?.phase))")
    mac.share = true; mac.paired = false; mac.pushContext()
    usleep(1_100_000)   // the Mac's rate: two offers a second from one connection
    let m = dev.snapshots.count
    dev.send([DeviceFiles.Source(url: src.appendingPathComponent("a.txt"), name: "a.txt")])
    _ = waitFor(10) { dev.snapshots.count > m && dev.last?.isOver == true }
    check(stopped(dev.last).map { $0.reason == "notPaired" && $0.byPeer } == true, "not paired: refused notPaired: \(String(describing: dev.last?.phase))")
    check(listing(mac.folder).isEmpty, "nothing kept")
    dev.stop(); mac.stop()
}

// MARK: - A hold: files pause, nothing of them waits, the person's input goes first

do {
    let mac = Mac("hold")
    let dev = Device(mac)
    let src = scratch.appendingPathComponent("src-hold")
    let big = make(src, "big.bin", 30_000_000)
    dev.files.windowOverride = 64 * 1024
    mac.parts.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    dev.send([DeviceFiles.Source(url: big, name: "big.bin")])
    check(waitFor(60) { dev.acked >= 1_000_000 }, "under way: \(why(dev, mac))")
    check(dev.link.hold(dev.connection), "the session's connection held (its path gone)")
    mac.parts.set(nil)   // held now: whatever the Mac reads from here was handed before the hold, or is a defect
    // Two of the clock's looks before the inputs: a part it handed while held would go out ahead of them.
    usleep(600_000)
    let partsAtHold = mac.count(.fileChunk)
    for i in 0..<5 { dev.link.send(input(i)) }
    usleep(400_000)
    check(mac.count(.fileChunk) == partsAtHold, "no part while held: \(mac.count(.fileChunk) - partsAtHold) more")
    check(mac.count(.input) == 0, "the inputs wait for the hold")
    check(dev.link.pendingBytes[.files] == 0, "nothing of the file handed while held")
    let released = now()
    _ = dev.link.unhold(dev.connection)
    let end = dev.end(60)
    if case .done? = end?.phase {} else { check(false, "the transfer finishes after the hold: \(String(describing: end?.phase))") }
    check((try? Data(contentsOf: mac.folder.appendingPathComponent("big.bin"))) == (try? Data(contentsOf: big)), "kept whole")
    let after = mac.messages.filter { $0.at >= released }
    check(after.prefix(5).allSatisfy { $0.kind == .input }, "after the hold the inputs first, then the file: \(after.prefix(6).map { $0.kind.rawValue })")
    // A hold with nothing else sent: no completion calls the file back, so the clock's look resumes it.
    mac.parts.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    dev.send([DeviceFiles.Source(url: big, name: "again.bin")])
    check(waitFor(60) { dev.snapshots.count > 0 && dev.last?.names == ["again.bin"] && dev.acked >= 1_000_000 }, "the next under way: \(why(dev, mac))")
    _ = dev.link.hold(dev.connection)
    mac.parts.set(nil)
    usleep(500_000)
    _ = dev.link.unhold(dev.connection)
    let again = dev.end(20)
    if case .done? = again?.phase {} else { check(false, "it resumes by itself after a quiet hold: \(String(describing: again?.phase))") }
    dev.stop(); mac.stop()
}

// MARK: - The person's input never queues behind more than one part

do {
    let mac = Mac("lanes")
    let dev = Device(mac)
    let src = scratch.appendingPathComponent("src-lanes")
    let big = make(src, "big.bin", 40_000_000)
    mac.partDelay = 1_500   // about 40 MB/s at the home window, so parts keep coming while the inputs go
    // And never more than 5 parts an input (610 in all, 508 allowed by the last input): the transfer outlasts the
    // inputs on a runner of any speed, where the delay alone lost the race to a slow input loop.
    mac.parts.set(8)
    dev.files.windowOverride = nil   // FileFlow's own: home, idle, then active as inputs go
    dev.send([DeviceFiles.Source(url: big, name: "big.bin")])
    check(waitFor(20) { dev.last?.phase == .sending }, "under way")
    let idle = dev.files.progress?.window
    var most = 0, windows = Set<Int>(), during = 0
    for i in 0..<100 {
        mac.parts.add(5)
        most = max(most, dev.link.pendingBytes[.files] ?? 0)
        dev.link.send(input(i))
        if let p = dev.files.progress { windows.insert(p.window); during += 1 }
        usleep(3_000)
    }
    mac.parts.set(nil)
    check(during == 100, "the inputs went while the file did: \(during) of 100")
    check(most <= FileFlow.chunkBytes + FileChunk.headerBytes + StreamMessage.headerLength,
          "at an input, at most one part's message pending ahead of it: \(most)")
    check(idle == FileFlow.homeIdle && windows == [FileFlow.shared],
          "idle at home 512 KiB; the person using the stream narrows it to 128 KiB: \(String(describing: idle)), \(windows.sorted())")
    let end = dev.end(60)
    if case .done? = end?.phase {} else { check(false, "done: \(String(describing: end?.phase))") }
    check(waitFor(5) { mac.count(.input) == 100 }, "every input arrived: \(mac.count(.input))")
    dev.stop(); mac.stop()
}

// MARK: - The connection no longer the session's: lost

do {
    let mac = Mac("lost")
    let dev = Device(mac)
    let src = scratch.appendingPathComponent("src-lost")
    let big = make(src, "big.bin", 30_000_000)
    dev.files.windowOverride = 64 * 1024
    mac.parts.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    dev.send([DeviceFiles.Source(url: big, name: "big.bin")])
    check(waitFor(60) { dev.acked >= 500_000 }, "under way: \(why(dev, mac))")
    let old = dev.connection!
    // The stand-in's queue is late, as on a slow machine: it is told of the second connection once this scene is over.
    mac.queue.async { usleep(300_000) }
    let other = dev.dial(mac) { dev.link.connection = $0; dev.link.prove($0, true) }   // a move without a fence: the session's connection is another
    let end = dev.end(5)
    mac.parts.set(nil)
    check(stopped(end).map { $0.reason == "lost" && !$0.byPeer } == true, "stopped lost: \(String(describing: end?.phase))")
    old.cancel()
    if let first = mac.connections.first { mac.hub.stop(connection: ObjectIdentifier(first), .lost, tellPeer: false) }
    mac.hub.queue.sync {}
    check(staged(mac.folder).isEmpty && listing(mac.folder).isEmpty, "the Mac deleted the partial when the old connection went")
    other.cancel(); mac.stop()
}

// MARK: - A move's fenced hand-over mid-transfer: nothing of the file waits or rides onto the new connection

do {
    let mac = Mac("fence")
    let dev = Device(mac)
    let src = scratch.appendingPathComponent("src-fence")
    let big = make(src, "big.bin", 30_000_000)
    dev.files.windowOverride = 64 * 1024
    mac.parts.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    dev.send([DeviceFiles.Source(url: big, name: "big.bin")])
    check(waitFor(60) { dev.acked >= 500_000 }, "under way: \(why(dev, mac))")
    let old = dev.connection!
    // The stand-in never echoes pings, so this fence stays up: what is sent from now waits for it.
    let nonce = Data((0..<8).map { _ in UInt8.random(in: 0 ... 255) })
    let new = dev.dial(mac) {
        dev.link.handOver(from: old, to: $0, fencePing: StreamMessage(kind: .ping, timestamp: 0, isKeyframe: false, payload: nonce).serialized(),
                          nonce: nonce)
    }
    for i in 0..<3 { dev.link.send(input(i)) }
    let end = dev.end(5)
    mac.parts.set(nil)
    check(stopped(end).map { $0.reason == "lost" && !$0.byPeer } == true, "the session moved: stopped lost: \(String(describing: end?.phase))")
    usleep(300_000)
    check(mac.messages.filter { $0.conn == 2 && ($0.kind == .fileChunk || $0.kind == .fileTransfer) }.isEmpty,
          "nothing of the file on the new connection")
    check(dev.link.pendingBytes[.files] == 0, "nothing of the file handed to it")
    check(mac.messages.filter { $0.conn == 2 && $0.kind == .input }.isEmpty, "the inputs wait for the fence, as before")
    _ = dev.link.dropHandOver()
    old.cancel(); new.cancel(); mac.stop()
}

// MARK: - What cannot be sent: a folder, a file gone, one that shrinks, too many

do {
    let mac = Mac("unreadable")
    let dev = Device(mac)
    let src = scratch.appendingPathComponent("src-unreadable")
    let folder = src.appendingPathComponent("Holiday", isDirectory: true)
    try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
    dev.send([DeviceFiles.Source(url: make(src, "a.txt", 5), name: "a.txt"), DeviceFiles.Source(url: folder, name: "Holiday")])
    let f = dev.end(10)
    check(stopped(f).map { $0.reason == DeviceFilesCopy.folderReason && $0.name == "Holiday" && !$0.byPeer } == true,
          "a folder: stopped before any offer, named: \(String(describing: f?.phase))")
    let n = dev.snapshots.count
    dev.send([DeviceFiles.Source(url: src.appendingPathComponent("missing.bin"), name: "missing.bin")])
    _ = waitFor(10) { dev.snapshots.count > n && dev.last?.isOver == true }
    check(stopped(dev.last).map { $0.reason == "cantRead" && $0.name == "missing.bin" } == true, "a file gone: cantRead: \(String(describing: dev.last?.phase))")
    check(mac.count(.fileTransfer) == 0, "the Mac heard nothing of either")
    var many: [DeviceFiles.Source] = []
    let tiny = make(src, "tiny.txt", 1)
    for i in 0...FilePolicy.maxFiles { many.append(DeviceFiles.Source(url: tiny, name: "t\(i).txt")) }
    let m = dev.snapshots.count
    dev.send(many)
    _ = waitFor(10) { dev.snapshots.count > m && dev.last?.isOver == true }
    check(stopped(dev.last).map { $0.reason == "tooMany" && !$0.byPeer } == true && mac.count(.fileTransfer) == 0,
          "501 files: tooMany here, before any offer: \(String(describing: dev.last?.phase))")
    // A file that shrinks while it goes: cantRead, the Mac told, its partial deleted.
    let shrink = make(src, "shrink.bin", 30_000_000)
    dev.files.windowOverride = 64 * 1024
    let k = dev.snapshots.count
    mac.parts.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    dev.send([DeviceFiles.Source(url: shrink, name: "shrink.bin")])
    check(waitFor(60) { dev.snapshots.count > k && dev.acked >= 300_000 }, "under way: \(why(dev, mac))")
    // Ten bytes short of its size: every part reads whole but the last, which comes up short. A short part
    // sent anyway would end at the Mac (`damaged`, by the Mac) instead of here.
    let h = try! FileHandle(forWritingTo: shrink); try! h.truncate(atOffset: 30_000_000 - 10); try! h.close()
    mac.parts.set(nil)
    let s = dev.end(20)
    check(stopped(s).map { $0.reason == "cantRead" && $0.name == "shrink.bin" && !$0.byPeer } == true,
          "a file that shrank: cantRead here, never a short part sent: \(String(describing: s?.phase))")
    _ = waitFor(5) { staged(mac.folder).isEmpty }
    check(staged(mac.folder).isEmpty && listing(mac.folder).isEmpty, "the Mac was told and deleted its partial")
    dev.stop(); mac.stop()
}

// MARK: - The person's own files go first: a Sill Folder transfer to the Mac gives way (polish-071)

do {
    let mac = Mac("yield")
    let macSync = scratch.appendingPathComponent("yield-mac-sync", isDirectory: true)
    try! fm.createDirectory(at: macSync, withIntermediateDirectories: true)
    mac.sync = macSync
    let devSync = scratch.appendingPathComponent("yield-dev-sync", isDirectory: true)
    let bigBytes = 20_000_000
    _ = make(devSync, "big.bin", bigBytes)
    mac.parts.set(30)     // the folder's file stays under way until the check lets it go
    let dev = Device(mac, sync: devSync)
    check(waitFor(30) { mac.count(.fileChunk) >= 10 }, "the Sill Folder's file on its way to the Mac: \(why(dev, mac))")
    let mine = make(scratch.appendingPathComponent("src-yield"), "mine.txt", 10_000)
    dev.send([DeviceFiles.Source(url: mine, name: "mine.txt")])
    usleep(100_000)
    mac.parts.set(nil)
    let end = dev.end(30)
    if case .done? = end?.phase {} else { check(false, "the person's send while the folder's transfer ran: done, never dropped: \(why(dev, mac))") }
    check(end?.names == ["mine.txt"] && listing(mac.folder).contains("mine.txt"), "…the person's own file, kept on the Mac: \(listing(mac.folder))")
    // The folder lists again once the person's transfer is over, and its file comes after all.
    check(waitFor(40) { (try? fm.attributesOfItem(atPath: macSync.appendingPathComponent("big.bin").path)[.size] as? NSNumber)?.intValue == bigBytes },
          "the Sill Folder's file synced once the person's was done: \(listing(macSync))")
    dev.stop(); mac.stop()
}

// MARK: - Sync the Sill Folder turned off stops the files on their way, both ways (review-071-ios-input, 6)

do {
    // To the Mac: 20 MB under way, held there until the switch goes off.
    let mac = Mac("switch-off-out")
    let macSync = scratch.appendingPathComponent("off-mac-sync", isDirectory: true)
    try! fm.createDirectory(at: macSync, withIntermediateDirectories: true)
    mac.sync = macSync
    let devSync = scratch.appendingPathComponent("off-dev-sync", isDirectory: true)
    _ = make(devSync, "big.bin", 20_000_000)
    mac.parts.set(30)
    let dev = Device(mac, sync: devSync)
    check(waitFor(30) { mac.count(.fileChunk) >= 10 }, "the Sill Folder's file on its way to the Mac: \(why(dev, mac))")
    dev.files.update(DeviceFiles.Context(mac: "Mac mini", syncOn: false, syncs: false))
    check(waitFor(10) { dev.files.progress == nil }, "the switch off: the file on its way stops here")
    mac.parts.set(nil)
    check(waitFor(10) { mac.hubIdle }, "and the Mac is told: its hub lets it go")
    let read = mac.count(.fileChunk)
    usleep(500_000)
    check(mac.count(.fileChunk) == read && listing(macSync).filter { !$0.hasPrefix(".") }.isEmpty,
          "nothing more of it goes, and nothing of it is kept: \(mac.count(.fileChunk)) parts, \(listing(macSync))")
    dev.stop(); mac.stop()
}
do {
    // From the Mac: the same the other way.
    let mac = Mac("switch-off-in")
    let macSync = scratch.appendingPathComponent("off-mac-sync-in", isDirectory: true)
    _ = make(macSync, "big.bin", 40_000_000)
    mac.sync = macSync
    mac.rooms.set(40)   // 2.6 MB of 40: it cannot end before the switch goes off
    let devSync = scratch.appendingPathComponent("off-dev-sync-in", isDirectory: true)
    try! fm.createDirectory(at: devSync, withIntermediateDirectories: true)
    let dev = Device(mac, sync: devSync)
    check(waitFor(30) { dev.files.receiving && mac.partsSent >= 20 }, "the Mac's file on its way here: \(mac.partsSent) parts")
    dev.files.update(DeviceFiles.Context(mac: "Mac mini", syncOn: false, syncs: false))
    check(waitFor(10) { !dev.files.receiving }, "the switch off: the file on its way here stops")
    mac.rooms.set(nil)
    check(waitFor(10) { mac.hubIdle }, "and the Mac is told")
    let sent = mac.partsSent
    usleep(500_000)
    check(mac.partsSent <= sent + 1 && listing(devSync).filter { !$0.hasPrefix(".") }.isEmpty
          && ((try? fm.contentsOfDirectory(atPath: dev.staging.path)) ?? []).isEmpty, "nothing more comes, nothing is kept: \(listing(devSync))")
    dev.stop(); mac.stop()
}
do {
    // A person's own file on its way as the switch goes off is not the folder's: it goes on.
    let mac = Mac("switch-off-own")
    let macSync = scratch.appendingPathComponent("off-mac-sync-own", isDirectory: true)
    try! fm.createDirectory(at: macSync, withIntermediateDirectories: true)
    mac.sync = macSync
    let dev = Device(mac, sync: scratch.appendingPathComponent("off-dev-sync-own", isDirectory: true))
    let mine = make(scratch.appendingPathComponent("src-off-own"), "mine.bin", 20_000_000)
    mac.parts.set(30)
    dev.send([DeviceFiles.Source(url: mine, name: "mine.bin")])
    check(waitFor(20) { dev.last?.phase == .sending && mac.count(.fileChunk) >= 10 }, "the person's own file under way: \(why(dev, mac))")
    dev.files.update(DeviceFiles.Context(mac: "Mac mini", syncOn: false, syncs: false))
    mac.parts.set(nil)
    let end = dev.end(60)
    if case .done? = end?.phase {} else { check(false, "the person's own file goes on to its end: \(String(describing: end?.phase))") }
    dev.stop(); mac.stop()
}

// MARK: - What the Sill Folder's sync says it did (SyncNotices): this device's own code against the Mac's own hub

do {
    let mac = Mac("notices")
    mac.folders = true
    let macSync = scratch.appendingPathComponent("notices-mac", isDirectory: true), devSync = scratch.appendingPathComponent("notices-dev", isDirectory: true)
    mac.sync = macSync
    func put(_ root: URL, _ path: String, _ text: String) {
        let url = root.appendingPathComponent(path)
        try! fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data(text.utf8).write(to: url)
    }
    func there(_ root: URL, _ path: String) -> Bool { fm.fileExists(atPath: root.appendingPathComponent(path).path) }
    typealias E = SyncNotices.Event
    // A first sync: a folder with two files and a file from the Mac, one of this device's to it, one both have otherwise.
    put(macSync, "Test/a.txt", "a"); put(macSync, "Test/b.txt", "b"); put(macSync, "top.txt", "top"); put(macSync, "notes.txt", "the Mac's")
    put(devSync, "mine.txt", "mine"); put(devSync, "gone.txt", "gone"); put(devSync, "notes.txt", "this device's")
    let dev = Device(mac, sync: devSync, depth: SyncPaths.maxDepth)
    let copy = "notes (Test iPad).txt"
    check(waitFor(60) { there(devSync, "Test/b.txt") && there(devSync, "top.txt") && there(devSync, "notes.txt") && there(macSync, "mine.txt")
                        && there(macSync, copy) && dev.settled > 0 && dev.events.count >= 7 && dev.movings.last == .some(nil) }, "the first sync done: \(listing(devSync)), \(listing(macSync))")
    let first = dev.events
    check(Set(first) == Set([E(.added, "Test", folder: true), E(.added, "Test/a.txt"), E(.added, "Test/b.txt"), E(.added, "top.txt"),
                             E(.keptBoth(copy: copy), "notes.txt"), E(.sent, "mine.txt", onMac: true), E(.sent, "gone.txt", onMac: true)]) && first.count == 7,
          "the first sync's events, each once, the conflict's two halves in one: \(first)")
    check(SyncNotices.notices(first.filter { !$0.onMac }, mac: "Mac mini", device: "iPad").map(\.text)
          == ["Kept both versions of “notes.txt” in the Sill Folder.", "Added 4 items to the Sill Folder."], "and its notices")
    check(dev.movings.last == .some(nil) && dev.movings.compactMap({ $0 }).allSatisfy { $0.paths.count == 4 && $0.updates == 0 && $0.written <= $0.total },
          "the files on their way, then none: \(dev.movings)")
    // Changes on both sides: a folder renamed, a file updated and one deleted on the Mac; a file deleted and a folder made
    // here. A round that finds nothing to do ends it, and says nothing of its own.
    dev.forgetEvents()
    let rested = dev.settled
    try! fm.moveItem(at: macSync.appendingPathComponent("Test"), to: macSync.appendingPathComponent("Trial"))
    put(macSync, "top.txt", "top, newer"); try! fm.removeItem(at: macSync.appendingPathComponent("mine.txt"))
    try! fm.removeItem(at: devSync.appendingPathComponent("gone.txt")); put(devSync, "Here/new.txt", "new")
    check(waitFor(60) { there(devSync, "Trial/a.txt") && !there(devSync, "mine.txt") && !there(macSync, "gone.txt") && there(macSync, "Here/new.txt")
                        && (try? String(contentsOf: devSync.appendingPathComponent("top.txt"), encoding: .utf8)) == "top, newer"
                        && dev.settled > rested && dev.events.count >= 6 }, "the changes synced: \(listing(devSync)), \(listing(macSync))")
    let then = dev.events
    check(Set(then) == Set([E(.renamed(to: "Trial"), "Test", folder: true), E(.updated, "top.txt"), E(.deleted, "mine.txt"),
                            E(.deleted, "gone.txt", onMac: true), E(.added, "Here", folder: true, onMac: true), E(.sent, "Here/new.txt", onMac: true)])
          && then.count == 6, "what the Mac changed here, and what this device's changes did there, each once: \(then)")
    check(SyncNotices.notices(then.filter(\.onMac), mac: "Mac mini", device: "iPad").map(\.text)
          == ["Sill Folder on Mac mini: 2 copied, 1 deleted."], "this device's changes on the Mac, in one line")
    // The file kept twice goes from the Mac and comes anew: new like any other, the conflict long over.
    dev.forgetEvents()
    try! fm.removeItem(at: macSync.appendingPathComponent("notes.txt"))
    check(waitFor(60) { dev.events == [E(.deleted, "notes.txt")] }, "deleted on the Mac: \(dev.events)")
    dev.forgetEvents()
    put(macSync, "notes.txt", "anew")
    check(waitFor(60) { there(devSync, "notes.txt") && !dev.events.isEmpty } && dev.events == [E(.added, "notes.txt")], "and added anew, said so: \(dev.events)")
    dev.stop(); mac.stop()
}

// MARK: - What one side cannot read is never taken as emptied: the other side keeps its files (the review of 2026-12-21)

do {
    let mac = Mac("unreadable-folder")
    mac.folders = true
    let macSync = scratch.appendingPathComponent("unread-mac", isDirectory: true), devSync = scratch.appendingPathComponent("unread-dev", isDirectory: true)
    mac.sync = macSync
    func put(_ root: URL, _ path: String, _ text: String) {
        let url = root.appendingPathComponent(path)
        try! fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data(text.utf8).write(to: url)
    }
    func there(_ root: URL, _ path: String) -> Bool { fm.fileExists(atPath: root.appendingPathComponent(path).path) }
    func shut(_ root: URL, _ path: String, _ mode: mode_t) { chmod(root.appendingPathComponent(path).path, mode) }
    put(macSync, "Trip/a.txt", "a"); put(macSync, "Trip/b.txt", "b"); put(macSync, "top.txt", "top")
    let dev = Device(mac, sync: devSync, depth: SyncPaths.maxDepth)
    check(waitFor(60) { there(devSync, "Trip/a.txt") && there(devSync, "Trip/b.txt") && there(devSync, "top.txt") && dev.settled > 0 }, "in step: \(listing(devSync))")
    for macs in [true, false] {
        let mine = macs ? macSync : devSync, other = macs ? devSync : macSync, side = macs ? "the Mac's" : "the device's"
        // A folder inside it: a file made beside it shows that the rounds go on without it.
        dev.forgetEvents()
        shut(mine, "Trip", 0o000)
        put(mine, "beside-\(macs).txt", "x")
        check(waitFor(60) { there(other, "beside-\(macs).txt") && dev.syncStatus?.unread == 1 && dev.syncStatus?.running == false },
              "\(side) folder unreadable: the rest syncs, and the line counts it: \(String(describing: dev.syncStatus))")
        check(there(other, "Trip/a.txt") && there(other, "Trip/b.txt") && !dev.events.contains { $0.what == .deleted }, "\(side) folder unreadable: its files stay on the other side: \(dev.events)")
        shut(mine, "Trip", 0o755)
        put(mine, "Trip/c-\(macs).txt", "c")
        check(waitFor(60) { there(other, "Trip/c-\(macs).txt") && dev.syncStatus?.unread == 0 }, "\(side) folder readable again: it syncs on: \(listing(other))")
        // The Sill Folder itself.
        let rested = dev.settled
        shut(mine, "", 0o000)
        check(waitFor(60) { macs ? dev.syncStatus?.refusal == "cantRead" : dev.syncStatus?.unreadable == true } && dev.settled == rested,
              "\(side) Sill Folder unreadable: said, nothing synced: \(String(describing: dev.syncStatus))")
        shut(mine, "", 0o755)
        check(["top.txt", "Trip/a.txt", "Trip/b.txt", "Trip/c-\(macs).txt"].allSatisfy { there(other, $0) && there(mine, $0) }, "…and every file is on both sides")
    }
    dev.stop(); mac.stop()
}

// MARK: - Sill's own copies go once their transfer ends; a second send while one runs

do {
    let mac = Mac("copies")
    let dev = Device(mac)
    let pick = DeviceFiles.outbox.appendingPathComponent("check-\(getpid())-\(UUID().uuidString)", isDirectory: true)
    let copy = make(pick, "IMG_0001.heic", 200_000)
    dev.send([DeviceFiles.Source(url: copy, name: "IMG_0001.heic", ownCopy: true, type: "public.heic")])
    let end = dev.end(20)
    if case .done? = end?.phase {} else { check(false, "done: \(String(describing: end?.phase))") }
    // The end's snapshot is published just before the copies go (on DeviceFiles' queue): wait for them, as for anything.
    check(waitFor(10) { !fm.fileExists(atPath: copy.path) && !fm.fileExists(atPath: pick.path) }, "the copy and its folder deleted after the transfer")
    // A second send while one runs: dropped, the running one's chip untouched, its own copy deleted.
    let src = scratch.appendingPathComponent("src-copies")
    let big = make(src, "big.bin", 20_000_000)
    dev.files.windowOverride = 64 * 1024
    mac.parts.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    dev.send([DeviceFiles.Source(url: big, name: "big.bin")])
    check(waitFor(20) { dev.last?.phase == .sending }, "under way")
    let pick2 = DeviceFiles.outbox.appendingPathComponent("check-\(getpid())-\(UUID().uuidString)", isDirectory: true)
    let copy2 = make(pick2, "IMG_0002.heic", 1_000)
    dev.send([DeviceFiles.Source(url: copy2, name: "IMG_0002.heic", ownCopy: true)])
    usleep(300_000)
    check(waitFor(10) { !fm.fileExists(atPath: copy2.path) } && dev.snapshots.allSatisfy { $0.names != ["IMG_0002.heic"] },
          "a second send while one runs: dropped, its copy deleted")
    mac.parts.set(nil)
    let end2 = dev.end(60)
    if case .done? = end2?.phase {} else { check(false, "the running one finishes: \(String(describing: end2?.phase))") }
    dev.stop(); mac.stop()
}

// MARK: - Files from the Mac: kept whole in Documents › From ‹Mac›, asked about, a pick, stops

func inPhases(_ d: Device) -> [String] {
    var out: [String] = []
    for s in d.incoming {
        let p: String
        switch s.phase {
        case .picking: p = "picking"
        case .asking: p = "asking"
        case .receiving: p = "receiving"
        case .done: p = "done"
        case .stopped(let r, _, let byPeer, _): p = "stopped:\(r)\(byPeer ? ":peer" : "")"
        }
        if out.last != p { out.append(p) }
    }
    return out
}
func macOffers(_ mac: Mac, _ urls: [URL]) { mac.hub.send(urls, to: mac.connections[0]) }
/// A kind 49 or 34 straight from the stand-in Mac, as a hostile Mac would send it.
func raw(_ mac: Mac, _ kind: StreamMessageKind, _ payload: Data) {
    mac.connections[0].send(content: StreamMessage(kind: kind, timestamp: 0, isKeyframe: false, payload: payload).serialized(),
                            completion: .contentProcessed { _ in })
}
func sha(_ d: Data) -> String { Base64URL.encode(Data(SHA256.hash(data: d))) }

do {
    // Not asking (Ask Before Receiving Files off): taken at once, kept whole, numbered on a second time.
    let mac = Mac("from-mac")
    let dev = Device(mac, askBefore: false)
    let src = mac.folder.appendingPathComponent("mac-src")
    let three = [make(src, "../Report:final.pdf", 3_000_000), make(src, "empty.txt", 0), make(src, "IMG_7.heic", 65_537)]
    macOffers(mac, three)
    let end = dev.inEnd(30)
    check(inPhases(dev) == ["receiving", "done"], "taken at once, then done: \(inPhases(dev))")
    if case .done(let kept)? = end?.phase {
        check(kept == ["Report-final.pdf", "empty.txt", "IMG_7.heic"], "kept under their cleaned names: \(kept)")
    } else { check(false, "done: \(String(describing: end?.phase))") }
    check(listing(dev.fromMac) == ["IMG_7.heic", "Report-final.pdf", "empty.txt"], "in Documents › From Mac mini: \(listing(dev.fromMac))")
    check((try? Data(contentsOf: dev.fromMac.appendingPathComponent("Report-final.pdf"))) == (try? Data(contentsOf: three[0]))
          && (try? Data(contentsOf: dev.fromMac.appendingPathComponent("IMG_7.heic"))) == (try? Data(contentsOf: three[2])), "byte for byte")
    check(((try? fm.contentsOfDirectory(atPath: dev.staging.path)) ?? []).isEmpty, "nothing left staged")
    let mode = (try? fm.attributesOfItem(atPath: dev.fromMac.appendingPathComponent("empty.txt").path))?[.posixPermissions] as? Int
    check(mode == 0o644, "kept 0644: \(String(describing: mode.map { String($0, radix: 8) }))")
    check(end?.folder?.path == dev.fromMac.path && end?.photos == ["IMG_7.heic"],
          "the folder and the photos for Save to Photos: \(String(describing: end?.folder)), \(String(describing: end?.photos))")
    check(mac.partsSent == 48, "the Mac's parts: 64 KiB each (\(mac.partsSent))")
    // The device is done before the Mac has read its done: the next offer waits for the Mac to let this one go.
    check(waitFor(10) { mac.hubIdle }, "the Mac let the first one go")
    macOffers(mac, [three[2]])
    _ = waitFor(20) { dev.incoming.filter { if case .done = $0.phase { return true }; return false }.count >= 2 }
    if case .done(let kept)? = dev.lastIn?.phase { check(kept == ["IMG_7 2.heic"], "the same name again: numbered (\(kept))") }
    else { check(false, "the second done: \(String(describing: dev.lastIn?.phase))") }
    dev.stop(); mac.stop()
}

do {
    // Asking (on): nothing comes before Accept; Decline tells the Mac; an offer that says asked but answers no pick
    // of this device's is asked about too.
    let mac = Mac("ask")
    let dev = Device(mac)
    let src = mac.folder.appendingPathComponent("mac-src")
    let one = make(src, "a.pdf", 300_000)
    macOffers(mac, [one])
    check(waitFor(10) { dev.lastIn?.phase == .asking }, "asked: \(inPhases(dev))")
    usleep(300_000)
    check(mac.partsSent == 0 && listing(dev.fromMac).isEmpty, "nothing comes before Accept")
    dev.files.acceptIncoming()
    let end = dev.inEnd(20)
    if case .done(let kept)? = end?.phase { check(kept == ["a.pdf"], "accepted: kept") } else { check(false, "accepted: \(String(describing: end?.phase))") }
    // The Mac's offers to a device have no rate, but one goes only once the last is let go (the device's done read).
    check(waitFor(10) { mac.hubIdle }, "the Mac let the accepted one go")
    macOffers(mac, [one])
    check(waitFor(10) { dev.lastIn?.phase == .asking && dev.incoming.count > 2 }, "asked again")
    dev.files.declineIncoming()
    let declined = dev.inEnd(10)
    if case .stopped(let r, _, let byPeer, _)? = declined?.phase { check(r == "declined" && !byPeer, "declined here") }
    else { check(false, "declined: \(String(describing: declined?.phase))") }
    check(listing(dev.fromMac) == ["a.pdf"] && mac.partsSent == 5, "nothing of the declined one: \(listing(dev.fromMac)), \(mac.partsSent) parts")
    // A hostile Mac's offer that says asked, with no pick of this device's: asked about all the same.
    let before = dev.incoming.count
    raw(mac, .fileTransfer, FileTransfer.offer(transfer: 4242, files: [.init(id: 1, name: "x.bin", size: 3)], asked: true).payload!)
    check(waitFor(10) { dev.incoming.count > before && dev.lastIn?.phase == .asking }, "an offer saying asked, not asked for: asked about")
    dev.files.declineIncoming()
    dev.stop(); mac.stop()
}

do {
    // Get Files: the pick, the Mac's panel (its TEST ONLY answer here), the files taken without asking.
    let mac = Mac("pick")
    let dev = Device(mac)
    let src = mac.folder.appendingPathComponent("mac-src")
    let chosen = [make(src, "chosen.txt", 10), make(src, "clip.mov", 200_000)]
    dev.files.pickFiles(on: dev.connection)
    check(waitFor(10) { mac.picks.count == 1 }, "the Mac asked for its Open panel")
    check(dev.lastIn?.phase == .picking && dev.lastIn?.inPicture == false, "the device waits for the Mac's panel")
    let serial = dev.lastIn?.serial
    mac.hub.pickShown(mac.connections[0], transfer: mac.picks[0].1, inPicture: true)
    check(waitFor(10) { dev.lastIn?.inPicture == true } && dev.lastIn?.phase == .picking && dev.lastIn?.serial == serial,
          "the Mac says the panel is in the picture: the same wait, now said so")
    mac.hub.pickEnded(mac.connections[0], transfer: mac.picks[0].1, urls: chosen)
    let end = dev.inEnd(20)
    check(inPhases(dev) == ["picking", "receiving", "done"] && end?.serial == serial && end?.asked == true,
          "taken without asking, the same transfer as the pick: \(inPhases(dev))")
    check(listing(dev.fromMac) == ["chosen.txt", "clip.mov"], "kept: \(listing(dev.fromMac))")
    // Nothing chosen: the device is told.
    check(waitFor(10) { mac.hubIdle }, "the Mac let the picked files go")
    usleep(5_100_000)                       // the Mac's spacing between one device's picks
    dev.files.pickFiles(on: dev.connection)
    check(waitFor(10) { mac.picks.count == 2 }, "a second pick")
    mac.hub.pickEnded(mac.connections[0], transfer: mac.picks[1].1, urls: nil)
    let none = dev.inEnd(10)
    if case .stopped(let r, _, let byPeer, _)? = none?.phase { check(r == "nothingChosen" && byPeer, "nothing chosen: said by the Mac") }
    else { check(false, "nothing chosen: \(String(describing: none?.phase))") }
    // The person stops waiting: the Mac is told, its panel closes.
    usleep(5_100_000)
    dev.files.pickFiles(on: dev.connection)
    check(waitFor(10) { mac.picks.count == 3 }, "a third pick")
    dev.files.cancelIncoming()
    check(waitFor(10) { dev.lastIn.map { if case .stopped = $0.phase { return true }; return false } == true }, "the device stopped asking")
    let late = dev.incoming.count
    mac.hub.pickEnded(mac.connections[0], transfer: mac.picks[2].1, urls: chosen)
    usleep(500_000)
    check(dev.incoming.count == late && listing(dev.fromMac) == ["chosen.txt", "clip.mov"], "the panel's late answer: nothing comes")
    dev.stop(); mac.stop()
}

do {
    // Stops: the device's Cancel, the Mac's lock, a lost connection, a damaged file, a second offer while one runs.
    let mac = Mac("in-stops")
    mac.roomDelay = 0.004                   // about 16 MB/s: 40 MB last a few seconds
    let dev = Device(mac, askBefore: false)
    let src = mac.folder.appendingPathComponent("mac-src")
    let big = make(src, "big.bin", 40_000_000)
    mac.rooms.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    macOffers(mac, [big])
    check(waitFor(20) { (dev.lastIn?.written ?? 0) >= 1_000_000 }, "under way")
    dev.files.cancelIncoming()
    let cancelled = dev.inEnd(10)
    mac.rooms.set(nil)
    if case .stopped(let r, _, let byPeer, _)? = cancelled?.phase { check(r == "cancelled" && !byPeer, "the device's Cancel") }
    else { check(false, "cancelled: \(String(describing: cancelled?.phase))") }
    check(((try? fm.contentsOfDirectory(atPath: dev.staging.path)) ?? []).isEmpty && listing(dev.fromMac).isEmpty, "its partial deleted, nothing kept")
    // Once the hub has read the device's cancel and let the transfer go, nothing more of it may go.
    check(waitFor(10) { mac.hubIdle }, "the Mac's hub let the cancelled one go")
    let partsAtCancel = mac.partsSent
    usleep(300_000)
    check(mac.partsSent <= partsAtCancel + 1, "the Mac stops sending (\(partsAtCancel) → \(mac.partsSent))")
    mac.rooms.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    macOffers(mac, [big])
    check(waitFor(20) { (dev.lastIn?.written ?? 0) >= 1_000_000 && dev.lastIn?.phase == .receiving }, "a second one under way")
    mac.hub.stopAll(.locked, tellPeer: true)
    let locked = dev.inEnd(10)
    mac.rooms.set(nil)
    if case .stopped(let r, _, let byPeer, _)? = locked?.phase { check(r == "locked" && byPeer, "the Mac locked: said by the Mac") }
    else { check(false, "locked: \(String(describing: locked?.phase))") }
    check(((try? fm.contentsOfDirectory(atPath: dev.staging.path)) ?? []).isEmpty, "its partial deleted")
    // A damaged file from a hostile Mac: its end's hash not its bytes'.
    let shown = dev.incoming.count
    raw(mac, .fileTransfer, FileTransfer.offer(transfer: 77, files: [.init(id: 5, name: "bad.bin", size: 4)]).payload!)
    check(waitFor(10) { dev.incoming.count > shown && dev.lastIn?.phase == .receiving }, "a raw offer taken")
    raw(mac, .fileChunk, FileChunk.pack(id: 5, name: "", total: 4, offset: 0, bytes: Data("abcd".utf8)))
    raw(mac, .fileTransfer, FileTransfer.end(transfer: 77, file: 5, sha256: sha(Data("abce".utf8))).payload!)
    let damaged = dev.inEnd(10)
    if case .stopped(let r, _, _, _)? = damaged?.phase { check(r == "damaged", "a wrong hash: damaged") }
    else { check(false, "damaged: \(String(describing: damaged?.phase))") }
    check(!listing(dev.fromMac).contains("bad.bin") && ((try? fm.contentsOfDirectory(atPath: dev.staging.path)) ?? []).isEmpty, "nothing kept, nothing left")
    // A lost connection mid-file.
    check(waitFor(10) { mac.hubIdle }, "the Mac's hub let the locked one go")
    mac.rooms.set(40)   // 2.6 MB of 40: it cannot end before what this part does to it
    macOffers(mac, [big])
    check(waitFor(20) { (dev.lastIn?.written ?? 0) >= 1_000_000 && dev.lastIn?.phase == .receiving }, "a third one under way")
    // A second offer while one runs: refused here, the running one goes on.
    let running = dev.lastIn?.serial
    raw(mac, .fileTransfer, FileTransfer.offer(transfer: 88, files: [.init(id: 9, name: "second.bin", size: 3)]).payload!)
    usleep(300_000)
    check(dev.incoming.allSatisfy { $0.names != ["second.bin"] } && dev.lastIn?.serial == running && dev.lastIn?.phase == .receiving,
          "a second offer while one runs: refused, the running one goes on")
    let other = NWConnection(host: "127.0.0.1", port: mac.port, using: .tcp)
    dev.link.connection = other
    dev.link.prove(other, true)
    let lost = dev.inEnd(10)
    mac.rooms.set(nil)
    if case .stopped(let r, _, let byPeer, _)? = lost?.phase { check(r == "lost" && !byPeer, "the session's connection changed: lost") }
    else { check(false, "lost: \(String(describing: lost?.phase))") }
    check(((try? fm.contentsOfDirectory(atPath: dev.staging.path)) ?? []).isEmpty, "its partial deleted")
    other.cancel()
    dev.stop(); mac.stop()
}

do {
    // Two windows of Sill, each with a Mac: they share the staging folder. A file on its way in one is kept whole, whatever
    // the other receives meanwhile, a file of the person's or the Sill Folder's own.
    let mac = Mac("window-one"), src = mac.folder.appendingPathComponent("mac-src")
    let one = Device(mac, askBefore: false)
    let big = make(src, "big.mov", 8_000_000)
    func staged() -> [String] { (try? fm.contentsOfDirectory(atPath: one.staging.path)) ?? [] }
    mac.rooms.set(40)   // 2.6 MB of 8: it cannot end before the other windows have theirs
    macOffers(mac, [big])
    check(waitFor(20) { mac.partsSent >= 20 && staged().count == 1 }, "one window's file under way")
    let second = Mac("window-two")
    let two = Device(second, askBefore: false, staging: one.staging)
    macOffers(second, [make(second.folder.appendingPathComponent("mac-src"), "small.txt", 100)])
    if case .done(let kept)? = two.inEnd(20)?.phase { check(kept == ["small.txt"], "another window's file comes meanwhile") }
    else { check(false, "another window's file: \(String(describing: two.lastIn?.phase))") }
    check(staged().count == 1, "the first one's is still there: \(staged())")
    let third = Mac("window-three")
    let macSync = scratch.appendingPathComponent("windows-mac-sync", isDirectory: true), devSync = scratch.appendingPathComponent("windows-dev-sync", isDirectory: true)
    _ = make(macSync, "note.txt", 200)
    try! fm.createDirectory(at: devSync, withIntermediateDirectories: true)
    third.sync = macSync
    let three = Device(third, sync: devSync, staging: one.staging)
    check(waitFor(30) { listing(devSync).contains("note.txt") }, "and a third's Sill Folder: \(listing(devSync))")
    check(staged().count == 1, "the first one's is still there after that too: \(staged())")
    mac.rooms.set(nil)
    if case .done(let kept)? = one.inEnd(30)?.phase { check(kept == ["big.mov"], "the first window's file is kept") }
    else { check(false, "the first window's file: \(String(describing: one.lastIn?.phase))") }
    check((try? Data(contentsOf: one.fromMac.appendingPathComponent("big.mov"))) == (try? Data(contentsOf: big)), "byte for byte")
    check(staged().isEmpty, "nothing left staged: \(staged())")
    for d in [one, two, three] { d.stop() }
    for m in [mac, second, third] { m.stop() }
}
do {
    // A file let go before its end (its window closed) leaves nothing, now that no later transfer cleans up after it; and
    // what an earlier run left goes at launch.
    let folder = scratch.appendingPathComponent("let-go", isDirectory: true)
    let inbox = DeviceInbox(staging: folder.appendingPathComponent("staging"), folder: { folder.appendingPathComponent($0) })
    func staged() -> [String] { (try? fm.contentsOfDirectory(atPath: inbox.staging.path)) ?? [] }
    do {
        let part = try! inbox.open(transfer: 1, file: 1)
        try! inbox.write(Data("half".utf8), to: part)
        check(staged().count == 1, "a file on its way is staged")
    }
    check(staged().isEmpty, "let go, nothing of it stays: \(staged())")
    _ = make(inbox.staging, "00000001-00000002.part", 10)
    inbox.cleanLeftovers()
    check(staged().isEmpty, "what an earlier run left goes at launch")
}

print("device-files: \(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
