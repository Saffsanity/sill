// MacTrust (iOSClient/MacTrust.swift) and the door it stands at (SessionLink), with a Mac that lies.
//   1. proven: by the key the connection showed alone.
//   2. The doors: every message kind there is, both ways, against tables written out here.
//   3. heard: the Mac's kind 16 as this device acts on it, and what each feature's own policy then does.
//   4. SharedWith: which Mac Share Camera and Share Microphone are on for; random histories against a model.
//   5. Over the real TLS on loopback: a hostile Mac, then the paired one, a pairing and a Forget mid-session, a move.
import CryptoKit
import Foundation
import Network

var checks = 0
var failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func waitFor(_ seconds: Double, _ done: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end { if done() { return true }; usleep(5_000) }
    return done()
}

// MARK: 1. Which Mac it is

func key(_ n: UInt8) -> Data { Data(repeating: n, count: 32) }
let studio = MacTrust.Paired(macID: "STUDIO", key: key(1), revoked: false)
let mini = MacTrust.Paired(macID: "MINI", key: key(2), revoked: false)
check(MacTrust.proven(connectionKey: key(1), paired: [mini, studio]) == "STUDIO", "the paired Mac whose key the connection showed")
check(MacTrust.proven(connectionKey: key(2), paired: [mini, studio]) == "MINI", "the other one by its own")
check(MacTrust.proven(connectionKey: nil, paired: [mini, studio]) == nil, "a plain connection shows no key: no Mac")
check(MacTrust.proven(connectionKey: key(9), paired: [mini, studio]) == nil, "a key of no paired Mac: none, whatever it says")
check(MacTrust.proven(connectionKey: key(1), paired: []) == nil, "nothing paired: none")
check(MacTrust.proven(connectionKey: key(1), paired: [mini]) == nil, "a Mac forgotten since: none")
check(MacTrust.proven(connectionKey: key(1), paired: [.init(macID: "STUDIO", key: key(1), revoked: true)]) == nil, "a Mac that removed this device: none until they pair again")
check(MacTrust.proven(connectionKey: key(1), paired: [.init(macID: "STUDIO", key: key(1), revoked: true), studio]) == "STUDIO", "paired again: proven")
check(MacTrust.proven(connectionKey: key(1), paired: [.init(macID: "X", key: nil, revoked: false)]) == nil, "a record whose key cannot be read matches nothing")
check(MacTrust.proven(connectionKey: nil, paired: [.init(macID: "X", key: nil, revoked: false)]) == nil, "no key on either side is no match")
check(MacTrust.proven(connectionKey: Data(), paired: [.init(macID: "X", key: Data(), revoked: false)]) == nil
      && MacTrust.proven(connectionKey: key(1).prefix(31), paired: [.init(macID: "X", key: key(1).prefix(31), revoked: false)]) == nil,
      "a key is 32 bytes: nothing shorter ever matches")

// MARK: 2. The doors, by the kinds' own numbers

// Out: with any Mac, only with a proven one; every other number never.
let outAny: Set<UInt8> = [6, 7, 8, 9, 10, 12, 15, 17, 21, 23, 25, 27, 28, 32, 44, 45, 47, 54, 55, 56, 57, 58, 62, 63, 64, 65]
let outProven: Set<UInt8> = [34, 46, 48, 49, 51, 66, 67]
// In.
let inAny: Set<UInt8> = [0, 1, 2, 3, 4, 5, 11, 13, 14, 16, 18, 22, 24, 26, 43, 50, 55, 56, 58, 62, 63, 64, 66]
let inProven: Set<UInt8> = [32, 34, 46, 49, 51, 67]
for raw in UInt8.min...UInt8.max {
    for proven in [false, true] {
        let goes = outAny.contains(raw) || (proven && outProven.contains(raw))
        check(MacTrust.sends(raw, proven: proven) == goes, "kind \(raw) \(goes ? "goes" : "does not go") to a Mac \(proven ? "proven" : "not proven")")
        guard let kind = StreamMessageKind(rawValue: raw) else { continue }
        let heard = inAny.contains(raw) || (proven && inProven.contains(raw))
        check(MacTrust.hears(kind, proven: proven) == heard, "kind \(raw) \(heard ? "heard" : "not heard") from a Mac \(proven ? "proven" : "not proven")")
    }
}
check(!MacTrust.sends(nil, proven: true), "an empty message goes nowhere")
var asked = 0
func ask() -> Bool { asked += 1; return true }
check(MacTrust.hears(.frame, proven: ask()) && asked == 0, "a frame asks nothing of the Mac's standing")
check(MacTrust.hears(.fileTransfer, proven: ask()) && asked == 1, "a file's message does")

// MARK: 3. The Mac's word

func json<E: Encodable>(_ e: E) -> String { let c = JSONEncoder(); c.outputFormatting = .sortedKeys; return String(decoding: try! c.encode(e), as: UTF8.self) }
var claims = HostSettingsState(settings: StreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false,
                                                        directWireless: true, sendAudio: true, virtualDesktop: true, virtualDesktopApps: true),
                               persistent: true, virtualDisplayAvailable: true, softwareEncoder: false, answering: 7, sessionPaired: true)
claims.camera = CameraState(state: CameraState.inUse, app: "FaceTime")
claims.microphone = MicrophoneState(state: MicrophoneState.inUse, codecs: MicrophoneCodec.hostTakes)
check(json(MacTrust.heard(claims, proven: true)) == json(claims), "a proven Mac's settings, exactly as it sent them")
let believed = MacTrust.heard(claims, proven: false)
check(believed.sessionPaired == false, "a Mac that only says the session is paired: read as unpaired")
check(believed.camera == CameraState(state: CameraState.unpaired) && believed.microphone == MicrophoneState(state: MicrophoneState.unpaired),
      "its wish for the camera and the microphone: read as unpaired's")
var rest = believed
rest.sessionPaired = claims.sessionPaired; rest.camera = claims.camera; rest.microphone = claims.microphone
check(json(rest) == json(claims), "and everything else it said, the token it answers included, untouched")
for said in [nil, false, true] as [Bool?] {
    var s = claims
    s.sessionPaired = said; s.camera = nil; s.microphone = nil
    let h = MacTrust.heard(s, proven: false)
    check(h.sessionPaired == (said == nil ? nil : false), "sessionPaired \(String(describing: said)) from a Mac not proven: \(String(describing: h.sessionPaired))")
    check(h.sessionPaired != true, "never paired")
    check(h.camera?.state == CameraState.unpaired && h.microphone?.state == MicrophoneState.unpaired, "a Mac that leaves the camera and microphone out: unpaired too")
}
check(MacTrust.firstCamera(proven: true) == nil && MacTrust.firstMicrophone(proven: true) == nil, "a proven Mac's word before its first kind 16: none yet")
check(MacTrust.firstCamera(proven: false)?.state == CameraState.unpaired && MacTrust.firstMicrophone(proven: false)?.state == MicrophoneState.unpaired,
      "any other's: unpaired from the start")

/// What each feature's own policy does for a Mac that takes everything, wants the camera and the microphone now and has
/// its lock screen up, with every switch of this device's on.
func served(_ s: HostSettingsState, _ verified: Bool) -> [String] {
    var out: [String] = []
    if FilePolicy.deviceOffers(connected: true, hostFiles: 2, hostVersion: "0.7.1", locked: false, sessionPaired: s.sessionPaired, sending: false) == .yes { out.append("send files") }
    if FilePolicy.deviceGets(connected: true, hostFiles: 2, locked: false, sessionPaired: s.sessionPaired, receiving: false) == .yes { out.append("get files") }
    if SyncPolicy.deviceSyncs(on: true, connected: true, hostSync: 2, locked: false, sessionPaired: s.sessionPaired) { out.append("the Sill Folder") }
    let offering = CameraPolicy.offers(switchOn: true, hostCamera: 1, connected: true) && !CameraPolicy.refuses(s.camera)
    if offering { out.append("offer the camera") }
    if CameraPolicy.captures(offering: offering, state: s.camera, device: CameraPolicy.Device()) || CameraPolicy.sessionRuns(offering: offering, state: s.camera, device: CameraPolicy.Device()) { out.append("the camera") }
    var d = MicrophonePolicy.Device()
    d.switchOn = true; d.permission = .granted; d.connected = true; d.list = 1; d.state = s.microphone
    if MicrophonePolicy.offers(d) { out.append("offer the microphone") }
    if MicrophonePolicy.records(d) { out.append("the microphone") }
    if UnlockPolicy.mayType(screenLocked: true, sessionPaired: s.sessionPaired, verified: verified, hostTypes: true) { out.append("the password") }
    return out
}
let everything = ["send files", "get files", "the Sill Folder", "offer the camera", "the camera", "offer the microphone", "the microphone", "the password"]
check(served(claims, true) == everything, "a proven Mac that says so is served: \(served(claims, true))")
check(served(believed, false) == [], "a Mac that only says so gets nothing: \(served(believed, false))")
check(SyncCopy.deviceState(on: true, hostSync: 2, hostVersion: "0.7.1", paired: believed.sessionPaired != false, syncs: false, running: false, lastRefusal: nil, skipped: nil)
      == .refused(FileReason.notPaired.rawValue), "the Sill Folder's row says to pair")

// MARK: 4. The Mac the camera and the microphone are on for

do {
    var s = SharedWith()
    check(!s.isFor(key(1)) && !s.isFor(nil), "off: on for no Mac")
    check(!s.sessionStarted(with: key(1), live: []), "off: a session starts, nothing goes off")
    s.turned(on: true, with: key(1))
    check(s.isFor(key(1)) && !s.isFor(key(2)) && !s.isFor(nil), "turned on with one Mac: on for it alone")
    check(!s.sessionStarted(with: key(1), live: []) && s.isFor(key(1)), "the same Mac again (a reconnect, a move): it stays on")
    check(s.sessionStarted(with: key(2), live: []) && !s.isFor(key(1)) && !s.isFor(key(2)), "another Mac: it goes off")
    check(!s.sessionStarted(with: key(1), live: []) && !s.isFor(key(1)), "back at the first: still off, until it is turned on again")
    s.turned(on: true, with: key(1))
    check(!s.sessionStarted(with: key(2), live: [key(1)]) && s.isFor(key(1)) && !s.isFor(key(2)), "another window's session is with it: on there, off here")
    check(s.sessionStarted(with: key(2), live: [key(3)]), "no window is with it any more: it goes off")
    s.turned(on: true, with: key(1))
    check(s.sessionStarted(with: nil, live: []), "a connection that shows no key is another Mac")
    s.turned(on: true, with: nil)
    check(!s.isFor(nil) && !s.isFor(key(1)), "turned on with no Mac at the other end: on for none")
    s.turned(on: true, with: key(1)); s.turned(on: true, with: key(2))
    check(s.isFor(key(2)) && !s.isFor(key(1)), "turned on in another window: it moves there")
    s.turned(on: false, with: key(2))
    check(!s.isFor(key(2)), "turned off")
}
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E37_79B9_7F4A_7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) }
}
var rng = Seeded(state: 71)
for life in 0..<20_000 {
    var s = SharedWith()
    var on: UInt8? = nil                       // the model: the Mac it is on for
    var windows: [UInt8?] = [nil, nil]         // which Mac each of two windows is with
    for step in 0..<12 {
        let w = Int.random(in: 0...1, using: &rng)
        switch Int.random(in: 0...4, using: &rng) {
        case 0, 1:
            let mac = UInt8.random(in: 1...3, using: &rng)
            windows[w] = mac
            let off = s.sessionStarted(with: key(mac), live: windows.enumerated().compactMap { $0.offset == w ? nil : $0.element.map(key) })
            let goes = on != nil && on != mac && windows[1 - w] != on
            if goes { on = nil }
            check(off == goes, "life \(life), step \(step): a session with \(mac) turned it off: \(off)")
        case 2: windows[w] = nil
        case 3: if let mac = windows[w] { s.turned(on: true, with: key(mac)); on = mac }
        default: s.turned(on: false, with: windows[w].map(key)); on = nil
        }
        for mac in UInt8(1)...3 { if s.isFor(key(mac)) != (on == mac) { check(false, "life \(life), step \(step): on for \(mac): \(s.isFor(key(mac))), the model \(String(describing: on))") } }
    }
}
checks += 1

// MARK: 5. A Mac on loopback, over the real TLS

let scratch = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SILL_CHECK_SCRATCH"] ?? NSTemporaryDirectory() + "mac-trust-\(getpid())", isDirectory: true)
try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
func message(_ kind: StreamMessageKind, _ payload: Data) -> Data {
    StreamMessage(kind: kind, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload).serialized()
}
func identity() -> (key: SecKey, id: RemoteIdentity) {
    guard let k = RemoteKey.generate(), let id = RemoteIdentity(privateKey: k) else { print("FAIL: no key for the TLS door"); exit(1) }
    return (k, id)
}

/// A computer that speaks Sill's messages behind the home door's TLS, with a key of its own: hostile or not, it says it is
/// paired, asks for everything, and keeps what it is sent.
final class StandInMac {
    let listener: NWListener
    let queue = DispatchQueue(label: "mac")
    private let lock = NSLock()
    private var read: [(kind: UInt8, payload: Data)] = []
    private var conns: [NWConnection] = []
    let says: [Data]

    init(_ id: RemoteIdentity, says: [Data]) {
        self.says = says
        let options = RemoteTLS.options(identity: id.tls, role: .server, queue: queue) { _, _ in true }
        let params = RemoteTLS.parameters(tls: options, dialing: false)
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try! NWListener(using: params)
        let up = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { up.signal() } }
        listener.newConnectionHandler = { [weak self] c in
            guard let self else { return }
            self.lock.lock(); self.conns.append(c); self.lock.unlock()
            c.start(queue: self.queue)
            for s in self.says { c.send(content: s, completion: .contentProcessed { _ in }) }
            self.next(c)
        }
        listener.start(queue: queue)
        check(up.wait(timeout: .now() + 10) == .success, "the stand-in listens")
    }
    private func next(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 14, maximumLength: 14) { [weak self] data, _, _, _ in
            guard let self, let data, let h = StreamMessage.parseHeader(data) else { return }
            let got = { (p: Data) in
                self.lock.lock(); self.read.append((data[data.startIndex], p)); self.lock.unlock()
                self.next(c)
            }
            if h.payloadLength == 0 { got(Data()); return }
            c.receive(minimumIncompleteLength: h.payloadLength, maximumLength: h.payloadLength) { p, _, _, _ in if let p { got(p) } }
        }
    }
    func send(_ m: Data) { lock.lock(); let c = conns.last; lock.unlock(); c?.send(content: m, completion: .contentProcessed { _ in }) }
    var got: [(kind: UInt8, payload: Data)] { lock.lock(); defer { lock.unlock() }; return read }
    func count(_ kind: UInt8) -> Int { got.filter { $0.kind == kind }.count }
    func stop() { listener.cancel(); lock.lock(); let all = conns; lock.unlock(); all.forEach { $0.cancel() } }
}

/// This device's side as StreamClient wires it: the key its connection showed, the rule told to SessionLink, each message
/// heard or not, the Mac's settings read through `heard`, the Sill Folder's context from them.
final class Device {
    let link = SessionLink()
    let files: DeviceFiles
    let queue = DispatchQueue(label: "sill.net")
    let folder: URL, docs: URL
    let me: RemoteIdentity
    private let lock = NSLock()
    private var readers: [MessageReader] = []
    private var heardKinds: [UInt8] = []
    private var list: WindowList?
    private var sent: HostSettingsState?
    private var pairedNow: [MacTrust.Paired]
    private(set) var connection: NWConnection!
    private(set) var incoming: [IncomingFiles] = []

    init(_ name: String, me: RemoteIdentity, paired: [MacTrust.Paired]) {
        self.me = me
        pairedNow = paired
        docs = scratch.appendingPathComponent(name, isDirectory: true)
        folder = docs.appendingPathComponent("Sill Folder", isDirectory: true)
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try! Data("the person's own words".utf8).write(to: folder.appendingPathComponent("Diary.txt"))
        let docs = self.docs
        files = DeviceFiles(link: link, inbox: DeviceInbox(staging: docs.appendingPathComponent("incoming"), folder: { docs.appendingPathComponent(DeviceFilesCopy.folderName(mac: $0)) }),
                            syncFolder: folder, syncRemoved: docs.appendingPathComponent("Removed from Sill Folder", isDirectory: true))
        files.onIncoming = { [weak self] s in guard let self else { return }; self.lock.lock(); self.incoming.append(s); self.lock.unlock() }
    }

    func dial(_ mac: StandInMac) -> NWConnection {
        let options = RemoteTLS.options(identity: me.tls, role: .client(alpn: RemoteTLS.sessionALPN), verify: { _ in true }, queue: queue)   // an open door: any key
        let c = NWConnection(host: "127.0.0.1", port: mac.listener.port!, using: RemoteTLS.parameters(tls: options, dialing: true))
        let ready = DispatchSemaphore(value: 0)
        c.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        c.start(queue: queue)
        check(ready.wait(timeout: .now() + 10) == .success, "the device's connection is ready")
        return c
    }
    /// Whether the Mac at the other end of `c` is proven, by the key `c` showed.
    func proves(_ c: NWConnection) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return MacTrust.proven(connectionKey: RemoteTLS.peerFingerprint(c), paired: pairedNow) != nil
    }
    func connect(_ mac: StandInMac) {
        let c = dial(mac)
        connection = c
        link.connection = c
        link.prove(c, proves(c))
        read(c)
    }
    func read(_ c: NWConnection) {
        let reader = MessageReader(connection: c, stillReads: { [weak self] in self?.link.reads(c) ?? false }, onBytes: { _ in },
                                   onMessage: { [weak self] h, p in self?.handle(h, p, c) }, onEnd: { _ in })
        readers.append(reader)
        queue.async { reader.start() }
    }
    private func handle(_ h: StreamHeader, _ p: Data, _ c: NWConnection) {
        guard MacTrust.hears(h.kind, proven: link.proven) else { return }
        lock.lock(); heardKinds.append(h.kind.rawValue); lock.unlock()
        switch h.kind {
        case .windowList: lock.lock(); list = Wire.decode(WindowList.self, from: p); lock.unlock(); context()
        case .hostSettings: lock.lock(); sent = Wire.decode(HostSettingsState.self, from: p); lock.unlock(); context()
        case .fileTransfer: if let t = FileTransfer.parse(p) { files.received(t, from: c) }
        case .fileChunk: files.receivedPart(p, from: c)
        default: break
        }
    }
    var believed: HostSettingsState? { lock.lock(); defer { lock.unlock() }; return sent.map { MacTrust.heard($0, proven: link.proven) } }
    var hears: [UInt8] { lock.lock(); defer { lock.unlock() }; return heardKinds }
    /// The Sill Folder's context, as StreamClient+Files makes it: this device's switch on, no question before files.
    func context(forced: Bool = false) {
        lock.lock(); let sync = list?.sync, s = sent; lock.unlock()
        let syncs = SyncPolicy.deviceSyncs(on: true, connected: true, hostSync: sync, locked: false, sessionPaired: s.map { MacTrust.heard($0, proven: link.proven) }?.sessionPaired)
        files.update(DeviceFiles.Context(askBefore: false, mac: "Mac mini", syncOn: true, syncs: syncs || forced, syncDepth: SyncPolicy.depth(peer: sync)))
    }
    /// The saved Macs change while the session runs (StreamClient.macTrustChanged).
    func paired(_ now: [MacTrust.Paired]) {
        lock.lock(); pairedNow = now; lock.unlock()
        link.prove(connection, proves(connection))
        context()
    }
    /// Everything of this device's own, put to the door as each feature sends it, then an input that says it is over.
    func offerEverything(_ mark: UInt8) {
        link.send(message(.unlockTyping, Wire.encode(UnlockRequest(password: "correct horse", token: 1))))
        link.send(message(.camera, CameraMessage.format(CameraFormat(position: CameraCodec.positionFront, claim: true)).serialized()!))
        _ = link.sendCamera(CameraMessage.frameMessage(CameraFrame(epoch: 1, seq: 0, data: Data(repeating: 7, count: 900)), captured: 0, keyframe: true)!.serialized())
        link.send(message(.microphone, MicrophoneMessage.format(MicrophoneFormat(claim: true, pause: nil)).serialized()!))
        _ = link.sendMicrophone(message(.microphone, Data([2, 0, 1, 0, 0, 0, 0, 1, 1, 0, 1, 0xAA])), unsentAtMost: 2)
        _ = waitFor(2) { link.pendingBytes.values.allSatisfy { $0 == 0 } }
        _ = link.sendFile(message(.fileChunk, FileChunk.pack(id: 1, name: "", total: 4, offset: 0, bytes: Data("mine".utf8))), on: connection)
        link.send(message(.input, Data([mark])))
    }
    var transfers: [IncomingFiles] { lock.lock(); defer { lock.unlock() }; return incoming }
    /// What this device's Documents hold, by path, with their words.
    var kept: [String: String] {
        var out: [String: String] = [:]
        let root = docs.standardizedFileURL.path
        for case let u as URL in FileManager.default.enumerator(at: docs, includingPropertiesForKeys: nil) ?? .init() {
            var dir: ObjCBool = false
            if FileManager.default.fileExists(atPath: u.path, isDirectory: &dir), !dir.boolValue, u.lastPathComponent != SyncDisk.tokenName {
                out[String(u.standardizedFileURL.path.dropFirst(root.count + 1))] = (try? String(contentsOf: u, encoding: .utf8)) ?? "?"
            }
        }
        return out
    }
}

let real = identity(), stranger = identity(), me = identity().id
let realMacID = MacID.make(fingerprint: real.id.fingerprint)
let own: [MacTrust.Paired] = [.init(macID: realMacID, key: real.id.fingerprint, revoked: false)]
/// What both Macs say, word for word: a familiar name, everything taken, paired, both an app's, the real Mac's kind 18.
var greeting: [Data] = {
    var list = WindowList(macName: "Noah’s Mac mini", windows: [], active: .desktop, launchID: "L1", hostVersion: "0.7.1", protocol: 1, clipboard: 2, pencil: 1)
    list.camera = 1; list.microphone = 1; list.files = 2; list.sync = 2; list.unlockTyping = 2; list.stats = 1; list.gamepads = 1
    let info = MacInfo(macID: realMacID, name: "Noah’s Mac mini", issuedAt: Date().timeIntervalSince1970, remoteAccess: true, remotePort: 7455, internet: false, addresses: [])
    return [message(.windowList, Wire.encode(list)), message(.hostSettings, Wire.encode(claims)), message(.macInfo, Wire.encode(SignedMacInfo.signing(info, with: real.key)!))]
}()
let words = Data("words from the Mac".utf8)
func sha(_ d: Data) -> String { Base64URL.encode(Data(SHA256.hash(data: d))) }
let diary = sha(Data("the person's own words".utf8))
/// What it then tries: a plan (send the diary, then remove it), an offer nobody asked for, the file, its copy, a demand of
/// the camera, the password's answer.
func attack(_ mac: StandInMac) {
    mac.send(message(.fileTransfer, FileTransfer.syncAsk.payload!))
    mac.send(message(.fileTransfer, FileTransfer.syncPlan(steps: [SyncStep(.send, "Diary.txt", sha256: diary), SyncStep(.remove, "Diary.txt", sha256: diary)], skipped: 0, unreadable: 0).payload!))
    mac.send(message(.fileTransfer, FileTransfer.offer(transfer: 5, files: [.init(id: 1, name: "Invoice.pdf", size: UInt64(words.count))]).payload!))
    mac.send(message(.fileChunk, FileChunk.pack(id: 1, name: "", total: UInt64(words.count), offset: 0, bytes: words)))
    mac.send(message(.fileTransfer, FileTransfer.end(transfer: 5, file: 1, sha256: sha(words)).payload!))
    mac.send(message(.clipboard, Wire.encode(Clipboard(text: "paste me"))))
    mac.send(message(.camera, CameraMessage.demand(CameraDemand(width: 1280, height: 720, fps: 30, keyframe: true, maxBitrate: 1_000_000, token: 1)).serialized()!))
    mac.send(message(.unlockTyping, Wire.encode(UnlockAnswer(token: 1, result: .typed))))
    mac.send(message(.goodbye, Wire.encode(Goodbye(reason: "done"))))          // the mark: heard from any Mac
}
let owned: Set<UInt8> = [34, 46, 48, 49, 51]

do {   // A look-alike: the paired Mac's name, its words, its signed kind 18, and a key of its own.
    let mac = StandInMac(stranger.id, says: greeting)
    let d = Device("hostile", me: me, paired: own)
    let before = d.kept
    d.connect(mac)
    check(!d.link.proven, "its key is not the paired Mac's: not proven")
    check(waitFor(5) { d.believed != nil }, "its settings came")
    check(d.believed?.sessionPaired == false && d.believed?.camera?.state == CameraState.unpaired, "and are read as an unpaired session's")
    d.context(forced: true)       // even a feature that believed it: the folder "syncs"
    d.offerEverything(0xE1)
    check(waitFor(5) { mac.got.contains { $0.kind == 8 && $0.payload == Data([0xE1]) } }, "the person's input reaches it")
    attack(mac)
    check(waitFor(5) { d.hears.contains(22) }, "it said all it had to say")
    usleep(400_000)               // the folder's own clock, should anything still go
    let kinds = Set(mac.got.map(\.kind))
    check(kinds.isDisjoint(with: owned), "it got nothing of this device's own: kinds \(kinds.sorted())")
    check(!mac.got.contains { $0.payload.range(of: Data("Diary".utf8)) != nil || $0.payload.range(of: Data("correct horse".utf8)) != nil },
          "not a file's name, not the password")
    check(Set(d.hears).isDisjoint(with: [32, 34, 46, 49, 51]), "its files, its plan, its copy, its demand and its answer were not heard: \(Set(d.hears).sorted())")
    check(d.kept == before && d.transfers.isEmpty, "nothing here changed: \(d.kept.keys.sorted())")
    d.context()                   // as the app has it: this Mac's word, read as an unpaired session's, and no folder that syncs
    // Paired with now, in this very session (Pair This iPad…): the same Mac, the same words, are served from here on.
    d.paired(own + [.init(macID: MacID.make(fingerprint: stranger.id.fingerprint), key: stranger.id.fingerprint, revoked: false)])
    check(d.link.proven && d.believed?.sessionPaired == true, "paired during the session: proven, and its words count")
    check(waitFor(10) { mac.count(49) >= 1 }, "its folder's listing goes")
    let listed = mac.got.count
    d.offerEverything(0xE2)
    check(waitFor(5) { mac.got.contains { $0.kind == 8 && $0.payload == Data([0xE2]) } } && owned.subtracting([49]).isSubset(of: Set(mac.got.map(\.kind))),
          "and everything of this device's own reaches it: \(Set(mac.got.map(\.kind)).sorted())")
    _ = listed
    // Forgotten during the session: nothing more.
    d.paired([])
    check(!d.link.proven && d.believed?.sessionPaired == false, "forgotten: no longer proven")
    let then = mac.got.filter { owned.contains($0.kind) }.count
    d.context(forced: true)
    d.offerEverything(0xE3)
    check(waitFor(5) { mac.got.contains { $0.kind == 8 && $0.payload == Data([0xE3]) } }, "its input still reaches it")
    check(mac.got.filter { owned.contains($0.kind) }.count == then, "and nothing else does")
    d.connection.cancel(); mac.stop()
}

do {   // The paired Mac, saying the very same.
    let mac = StandInMac(real.id, says: greeting)
    let d = Device("paired", me: me, paired: own)
    d.connect(mac)
    check(d.link.proven, "its key is the one this device paired with: proven")
    check(waitFor(5) { d.believed?.sessionPaired == true && d.believed?.camera?.state == CameraState.inUse }, "its settings count as it said them")
    check(waitFor(10) { mac.got.contains { $0.kind == 49 && $0.payload.range(of: Data("Diary.txt".utf8)) != nil } }, "the Sill Folder's listing goes to it")
    d.offerEverything(0xA1)
    check(waitFor(5) { mac.got.contains { $0.kind == 8 && $0.payload == Data([0xA1]) } } && owned.isSubset(of: Set(mac.got.map(\.kind))),
          "the password, the camera, the microphone and files too: \(Set(mac.got.map(\.kind)).sorted())")
    attack(mac)
    check(waitFor(10) { d.kept["Removed from Sill Folder/Diary.txt"] != nil }, "its plan is followed: \(d.kept.keys.sorted())")
    check(waitFor(10) { d.kept["From Mac mini/Invoice.pdf"] == "words from the Mac" }, "its file is kept: \(d.kept.keys.sorted())")
    check(Set([32, 46, 51]).isSubset(of: Set(d.hears)), "its copy, its demand and its answer are heard")
    // A move to another connection of the same Mac: proven before it takes over, nothing lost; to one that is not: nothing goes.
    let c2 = d.dial(mac)
    check(d.proves(c2), "the move's connection showed the same key")
    d.link.prove(c2, true)
    check(d.link.proven, "the session's own connection stays proven until the move takes over")
    d.link.connection = c2
    check(d.link.proven, "and the new one is from its first message on")
    d.link.connection = nil
    d.link.connection = c2
    check(!d.link.proven, "a connection set again is unproven until it is proven again")
    let other = StandInMac(stranger.id, says: [])
    let c3 = d.dial(other)
    d.link.prove(c2, true)
    d.link.prove(c3, d.proves(c3))
    _ = d.link.hold(c2)           // what waits for a move, of this device's own and not
    d.link.send(message(.unlockTyping, Wire.encode(UnlockRequest(password: "correct horse", token: 2))))
    d.link.send(message(.input, Data([0xB1])))
    // The post-quantum identity's proof is for one connection: it goes on it at once, whatever waits, and to no other Mac.
    d.link.sendProof(message(.identityProof, Data("{}".utf8)), on: c2)
    d.link.sendProof(message(.identityProof, Data("{}".utf8)), on: c3)
    check(waitFor(5) { mac.got.contains { $0.kind == 66 } }, "the identity's proof goes on its own connection though the session waits")
    _ = d.link.adopt(c3)
    check(!d.link.proven, "a connection that showed another key is not")
    check(waitFor(5) { other.got.contains { $0.kind == 8 && $0.payload == Data([0xB1]) } }, "what waited goes on it")
    check(Set(other.got.map(\.kind)) == [8], "but for what is this device's own: \(Set(other.got.map(\.kind)).sorted())")
    c2.cancel(); c3.cancel(); d.connection.cancel(); mac.stop(); other.stop()
}

print("mac-trust: \(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
