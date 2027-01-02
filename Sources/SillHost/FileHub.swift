import Foundation
import Network
import CryptoKit
import UniformTypeIdentifiers
import StreamProtocol

/// Files between devices and this Mac (docs/files-plan.md §7), both ways, on a queue of its own.
///
/// From a device: every transfer a paired device offers this Mac. The server hands it kinds 34 and 49 from its
/// network queue with the lock's reading at their arrival (`received`), never through the coordinator's
/// `onMessage`, so no part costs the main actor a hop. Here each offer is answered by the rules (FilePolicy.answer,
/// with LockPolicy's judgement of the lock at the reading it arrived at and the reading now), each accepted
/// transfer kept in its ledger (FileReceiver), and every write, hash, mark and move done through FileStore.
///
/// To a device (docs/files-plan.md §5.4, §7.5): files the Mac's person chose for a device (Sill's menu), or the
/// device's own pick (its Get Files, answered by the Mac's Open panel, `onPick`), offered only to a device whose
/// hello says it takes files, paired, on an unlocked Mac with Share files with devices on (FilePolicy.macOffers,
/// takesPick); each file read in parts here, hashed as it goes, and handed to the server one part at a time
/// (`sendPart`), which holds it while the picture needs the link and says when it went (`room`); the sender's
/// ledger (FileSender) keeps within the device's acknowledgement window (FileFlow.window: away, the person using
/// the stream, the link behind).
///
/// A transfer either way stops at a lock, a cut-off, the device leaving, the Mac's switch going off and a quit, and
/// what was partial is deleted then (and what a crash left, before the next transfer into the folder); what was
/// kept stays. Logs carry counts and sizes, never a name (FilesCopy).
///
/// Threading: every decision, read, write and timer on `sill.files`. The main actor pushes what it knows
/// (`update`: the switch, the folder, each session's name, pairing, hello and route) and starts and stops transfers
/// (`send`, `pickEnded`, `stop`, `stopAll`); the callbacks (`onOffer`, `onPick`, `onPickClosed`, `onRunning`) come
/// on `sill.files`, and their owners hop.
final class FileHub: @unchecked Sendable {
    /// What the main actor tells the hub, pushed at each change.
    struct Context: Equatable {
        /// Share files with devices, on a host with an identity (none at the CLI's plain door).
        var share = false
        /// This host gives files to a device that asks (`WindowList.files` 2: the Open panel, or a test host's
        /// TEST ONLY choice): a pick is shown, else refused `off`.
        var gives = false
        /// Where kept files go.
        var folder = FileStore.defaultDestination
        /// That place in a device's words ("Downloads › Sill").
        var place = FilesCopy.defaultPlace
        /// This Mac's name as its devices know it, for words sent to one from before a reason.
        var mac = "This Mac"
        /// Each connected session: its name for the log and Where from, whether its key is on the trust list now
        /// (StreamCoordinator.sessionPaired), whether its hello takes files, and what its window reads.
        var peers: [ObjectIdentifier: Peer] = [:]
        /// Sync the Sill Folder with Devices (docs/files-sync-plan.md), on a host with an identity, or a test host's
        /// SILL_TEST_SYNC_DIR.
        var sync = false
        /// The Sill Folder, its index and where removed files go (FolderSync.Places).
        var syncPlaces = FolderSync.Places.standard
    }

    struct Peer: Equatable {
        var name: String
        var paired: Bool
        /// Its hello said `files` 1 or more (Hello.files): the Mac may offer it files.
        var takesFiles = false
        /// Through the remote door.
        var away = false
        /// The Mac's judgement of its link: behind or stalled (LinkJudge).
        var linkBehind = false
        /// Its hello said `sync` 1 (Hello.sync): the Mac may answer its listing and offer it the Sill Folder's files.
        var takesSync = false
        /// Its hello said `sync` 2 (SyncPolicy.folders): folders inside the Sill Folder sync with it too.
        var takesFolders = false
        /// Its paired key's index name (FolderSync.key), nil for a session with no key.
        var key: String?
    }

    /// One transfer on its way from a device.
    private final class Incoming {
        var receiver: FileReceiver
        let connection: NWConnection
        let store: FileStore
        let device: String
        let started: Double
        let drop: FileTransfer.Point?
        var staging: FileStore.Staging?
        /// The whole percent Sill's menu was last told (`publish`).
        var shown = -1
        /// A Sill Folder transfer: each file's move (where it goes and what it may replace), by its id.
        var sync: [UInt32: SyncMove]?
        var pendingDone: FileTransfer?

        init(receiver: FileReceiver, connection: NWConnection, store: FileStore, device: String, started: Double,
             drop: FileTransfer.Point? = nil) {
            self.receiver = receiver; self.connection = connection; self.store = store; self.device = device
            self.started = started; self.drop = drop
        }
    }

    /// One transfer on its way to a device: the Mac's files, read in parts.
    private final class Outgoing {
        var sender: FileSender
        let connection: NWConnection
        let urls: [URL]
        let files: [FileTransfer.File]
        let device: String
        let started: Double
        /// The folders of the .zip files made for it (a document saved as a package), deleted when it ends.
        var temps: [URL] = []
        /// The whole percent Sill's menu was last told (`publish`).
        var shown = -1
        /// A part was handed to the server and has not gone to the connection yet (`room` says when).
        var awaitingRoom = false
        /// The file being read, its handle, and how far.
        var reading: (index: Int, handle: FileHandle, at: UInt64)?
        var hash = SHA256()
        /// A Sill Folder transfer: its files read through `O_NOFOLLOW`, its end told to FolderSync.
        var sync = false

        init(sender: FileSender, connection: NWConnection, urls: [URL], files: [FileTransfer.File], device: String, started: Double) {
            self.sender = sender; self.connection = connection; self.urls = urls; self.files = files; self.device = device
            self.started = started
        }
    }

    /// A device's pick waiting for the Mac's Open panel (one at a time, for every device).
    private struct Pick {
        let connection: NWConnection
        var id: ObjectIdentifier { ObjectIdentifier(connection) }
        let transfer: UInt32
        let at: Double
    }

    enum DropOutcome: Equatable, Sendable {
        case droppedInto(String)
        case refused(String?)
    }

    let queue = DispatchQueue(label: "sill.files", qos: .utility)
    private let gate: LockGate
    private let sendMessage: (FileTransfer, NWConnection) -> Void
    private let sendPart: (Data, NWConnection) -> Void
    private let lastInput: (NWConnection) -> Double?
    private var context = Context()
    private var store: FileStore
    private var incoming: [ObjectIdentifier: Incoming] = [:]
    private var outgoing: [ObjectIdentifier: Outgoing] = [:]
    private var arrivals: [ObjectIdentifier: [Double]] = [:]
    private var pick: Pick?
    /// When each device's last pick ended (FilePolicy.pickSpacing).
    private var pickClosed: [ObjectIdentifier: Double] = [:]
    private var timer: DispatchSourceTimer?
    /// The folders whose leftovers this launch has cleaned: each the first time a transfer is offered into
    /// it, never at launch, so a Mac whose devices never send a file never has Sill look into its Downloads
    /// (whether macOS asks about a folder Sill made at an earlier launch is not documented: the plan's §16).
    /// The Sill Folder the same, from its first sync offer.
    private var cleaned = Set<URL>()
    /// What a crash or a forced quit left half written in `store`'s staging folder deleted, once a launch, before the
    /// first transfer into that folder.
    private func cleanOnce(_ store: FileStore) {
        guard cleaned.insert(store.destination).inserted else { return }
        let gone = store.cleanLeftovers()
        if gone > 0 { print("Files: deleted \(gone == 1 ? "1 partial file" : "\(gone) partial files") a transfer left before.") }
    }
    private lazy var refusals = RefusalSummary(queue: queue, categories: FileReason.allCases.map(\.rawValue),
                                               format: FilesCopy.refusedLine)
    /// TEST ONLY (SILL_TEST_FILES_LOG=1, a test host): each decision with its sizes, never a name or a byte.
    private let testLog: Bool
    /// TEST ONLY (SILL_TEST_FILES_FREE=<bytes>, a test host): the free space the rule reads.
    private let testFree: UInt64?
    /// Where the .zip files of documents saved as packages are made (FileItems.zipFolder; a check's scratch folder).
    private let zipFolder: URL
    /// How long a pick's panel waits: FilePolicy.panelLimit. TEST ONLY: the file-hub check's own, set before its picks.
    var panelLimit = FilePolicy.panelLimit
    /// The Sill Folder's rounds (docs/files-sync-plan.md), on this queue.
    let folderSync: FolderSync
    /// A device's offer or pick: a person at it (DisplayWake). On `sill.files`.
    var onOffer: ((ObjectIdentifier) -> Void)?
    /// A device's pick to answer (the Open panel), with its transfer. On `sill.files`.
    var onPick: ((ObjectIdentifier, UInt32) -> Void)?
    /// The pick's panel must close: its time ran out, the device left, the Mac locked, the switch went off. On
    /// `sill.files`.
    var onPickClosed: ((ObjectIdentifier, UInt32) -> Void)?
    /// An offer carrying a drop point was accepted (`id`), so the coordinator can snapshot the intended stream source.
    var onDropOfferAccepted: ((ObjectIdentifier) -> Void)?
    /// A peer left or lost pairing (`id`), so any queued drop for it is cancelled too.
    var onDropPeerGone: ((ObjectIdentifier) -> Void)?
    /// How many transfers run now, either way, at each change. On `sill.files`.
    var onRunning: ((Int) -> Void)?
    /// Each transfer as Sill's menu shows it (FilesMenu.Transfer), by its session, at each change: offered, accepted,
    /// a whole percent more, done, stopped, or the Mac's files not offered and why. On `sill.files`.
    var onTransfer: ((ObjectIdentifier, FilesMenu.Transfer) -> Void)?
    /// When an accepted transfer carried a drop point (`FileTransfer.Point`), attempts the drop on the
    /// main actor once every file is kept and reports the outcome for `done`. On `sill.files`.
    var onDrop: ((ObjectIdentifier, FileTransfer.Point, URL, [String], @escaping (DropOutcome) -> Void) -> Void)?

    /// `send`: a transfer's kind 49 to a device (StreamServer.sendFileMessage); `sendPart`: one whole kind 34 of
    /// the Mac's to a device (StreamServer.sendFilePart, which calls `room` once it went); `lastInput`: when a
    /// device last sent input (StreamServer.lastInput), by ProcessInfo's uptime.
    init(gate: LockGate, folder: URL, testLog: Bool = false, testFree: UInt64? = nil, zipFolder: URL = FileItems.zipFolder,
         send: @escaping (FileTransfer, NWConnection) -> Void,
         sendPart: @escaping (Data, NWConnection) -> Void = { _, _ in },
         lastInput: @escaping (NWConnection) -> Double? = { _ in nil }) {
        self.gate = gate
        self.sendMessage = send
        self.sendPart = sendPart
        self.lastInput = lastInput
        self.testLog = testLog
        self.testFree = testFree
        self.zipFolder = zipFolder
        context.folder = folder
        store = FileStore(destination: folder)
        folderSync = FolderSync(queue: queue, places: context.syncPlaces, testLog: testLog)
        folderSync.send = send
        folderSync.push = { [unowned self] moves, c in offerSync(moves, to: c) }
        folderSync.personSending = { [unowned self] id in personSending(id) }
    }

    /// The monotonic clock every rule here compares.
    private static func clock() -> Double { ProcessInfo.processInfo.systemUptime }

    // MARK: From the main actor

    /// What the coordinator knows now. Share files turned off stops every person's transfer (`off`), the Sill Folder's
    /// own switch every one of its own (each switch its own transfers alone: until 2026-12-25, with Share files off, any
    /// change here, a device that joined or left, stopped the Sill Folder's too); a session no longer paired, its own (`notPaired`); a session gone, its own (`lost`, nobody told). A new folder
    /// takes the next transfer; one on its way finishes where it began.
    func update(_ new: Context) {
        queue.async { [self] in
            let old = context
            context = new
            if old.folder != new.folder { store = FileStore(destination: new.folder) }
            folderSync.configure(new.syncPlaces)
            if !new.sync {
                if old.sync { folderSync.stopAll() }
                for (id, i) in incoming where i.sync != nil { perform(i.receiver.stop(.off, tellPeer: true), i, id: id, now: Self.clock()) }
                for (id, o) in outgoing where o.sync { perform(o.sender.stop(.off, tellPeer: true), o, id: id) }
            }
            for id in old.peers.keys where new.peers[id] == nil || new.peers[id]?.paired != true { folderSync.forget(id); listings[id] = nil }
            for id in Set(incoming.keys).union(outgoing.keys) {
                if new.peers[id] == nil { stop(id, .lost, tellPeer: false) }
                else if new.peers[id]?.paired != true { stop(id, .notPaired, tellPeer: true) }
                else if !new.share {
                    if let i = incoming[id], i.sync == nil { perform(i.receiver.stop(.off, tellPeer: true), i, id: id, now: Self.clock()) }
                    if let o = outgoing[id], !o.sync { perform(o.sender.stop(.off, tellPeer: true), o, id: id) }
                }
            }
            if let p = pick {
                if !new.share || !new.gives { closePick(.off, tellPeer: true) }
                else if new.peers[p.id] == nil { closePick(.lost, tellPeer: false) }
                else if new.peers[p.id]?.paired != true { closePick(.notPaired, tellPeer: true) }
            }
            for id in old.peers.keys where new.peers[id]?.paired != true {
                onDropPeerGone?(id)
            }
            for id in arrivals.keys where new.peers[id] == nil { arrivals[id] = nil }
            for id in pickClosed.keys where new.peers[id] == nil { pickClosed[id] = nil }
        }
    }

    /// One session's transfers stop: it left (`lost`, `tellPeer` false), it was cut off (`notPaired`).
    func stop(connection id: ObjectIdentifier, _ reason: FileReason, tellPeer: Bool) {
        queue.async { [self] in
            stop(id, reason, tellPeer: tellPeer)
            if pick?.id == id { closePick(reason, tellPeer: tellPeer) }
            onDropPeerGone?(id)
            if !tellPeer { arrivals[id] = nil; pickClosed[id] = nil }
        }
    }

    /// One session's transfer one way stops: Sill's menu's Stop Transfer (`cancelled`, the device told).
    func stop(connection id: ObjectIdentifier, toDevice: Bool, _ reason: FileReason) {
        queue.async { [self] in
            if toDevice, let o = outgoing[id] { perform(o.sender.stop(reason, tellPeer: true), o, id: id) }
            if !toDevice, let i = incoming[id] { perform(i.receiver.stop(reason, tellPeer: true), i, id: id, now: Self.clock()) }
        }
    }

    /// Every transfer stops: the Mac locked (`locked`), its switch went off (`off`).
    func stopAll(_ reason: FileReason, tellPeer: Bool) {
        queue.async { [self] in
            for id in Set(incoming.keys).union(outgoing.keys) { stop(id, reason, tellPeer: tellPeer) }
            if pick != nil { closePick(reason, tellPeer: tellPeer) }
        }
    }

    /// At quit (HostShutdown): every transfer stopped and every partial deleted before the process ends.
    /// Waits for the hub's queue (which never waits for the main thread) for a second at most, so a write
    /// stuck on a slow volume never holds the quit; what it leaves goes before the next transfer.
    func quit() {
        let done = DispatchSemaphore(value: 0)
        queue.async { [self] in
            for id in Set(incoming.keys).union(outgoing.keys) { stop(id, .lost, tellPeer: true) }
            if pick != nil { closePick(.lost, tellPeer: true) }
            for folder in cleaned { FileStore(destination: folder).cleanLeftovers() }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1)
    }

    /// The Mac's files to a device: chosen by the Mac's person (Sill's menu), or, with `pick`, the answer to the
    /// device's own pick (its transfer, so the device takes them without asking). Offered only as
    /// FilePolicy.macOffers allows; a pick refused says why to the device (`cancel`), the menu's in the log.
    func send(_ urls: [URL], to connection: NWConnection, pick transfer: UInt32? = nil) {
        queue.async { [self] in prepare(urls, to: connection, pick: transfer) }
    }

    /// The pick's Open panel closed (`urls` the files chosen; nil or none: nothing chosen, or `reason` with its
    /// `message`: nobody could see the panel, `dark`), or the test host's choice answered it.
    func pickEnded(_ connection: NWConnection, transfer: UInt32, urls: [URL]?, reason: FileReason = .nothingChosen,
                   message: String? = nil) {
        queue.async { [self] in
            let id = ObjectIdentifier(connection)
            guard let p = pick, p.id == id, p.transfer == transfer else { return }
            pick = nil
            pickClosed[id] = Self.clock()
            guard let urls, !urls.isEmpty else {
                sendMessage(.cancel(transfer: transfer, reason: reason, message: message), connection)
                if reason != .nothingChosen { print(FilesCopy.notOfferedLine(reason.rawValue, device: name(id))) }
                if testLog { print("Test files: the pick of \(name(id)) ended with nothing chosen\(reason == .nothingChosen ? "" : " (\(reason.rawValue))")") }
                running()
                return
            }
            prepare(urls, to: connection, pick: transfer)
        }
    }

    /// The pick's Open panel is up: in the devices' picture, or on this Mac's own screen alone. The device that asked is told
    /// where to look (`picking`); nothing once the pick is over.
    func pickShown(_ connection: NWConnection, transfer: UInt32, inPicture: Bool) {
        queue.async { [self] in
            let id = ObjectIdentifier(connection)
            guard pick?.id == id, pick?.transfer == transfer else { return }
            sendMessage(.picking(transfer: transfer, inPicture: inPicture), connection)
            if testLog { print("Test files: told \(name(id)) the panel is \(inPicture ? "in its picture" : "on this Mac's screen alone")") }
        }
    }

    /// The pick of `connection` ends without files, from the main actor (a device picked another source, which the panel is
    /// not in): the device is told, and the panel's owner to close it (`onPickClosed`).
    func endPick(_ connection: NWConnection, transfer: UInt32, _ reason: FileReason) {
        queue.async { [self] in
            guard let p = pick, p.id == ObjectIdentifier(connection), p.transfer == transfer else { return }
            closePick(reason, tellPeer: true)
        }
    }

    // MARK: From the network queue

    /// Kind 34 or 49 from `connection`, with the lock's reading as it arrived. `done` is called once it is
    /// dealt with (the server reads on only while little waits here).
    func received(_ message: StreamMessage, from connection: NWConnection, arrived: LockPolicy.Reading,
                  done: @escaping () -> Void) {
        queue.async { [self] in
            handle(message, from: connection, arrived: arrived)
            done()
        }
    }

    /// The server handed `connection` the part it held (StreamServer.onFileRoom): the next may be read.
    func room(_ connection: NWConnection) {
        queue.async { [self] in
            let id = ObjectIdentifier(connection)
            guard let o = outgoing[id], o.connection === connection else { return }
            o.awaitingRoom = false
            pump(o, id: id)
        }
    }

    private func handle(_ m: StreamMessage, from c: NWConnection, arrived: LockPolicy.Reading) {
        let id = ObjectIdentifier(c)
        let now = Self.clock()
        switch m.kind {
        case .fileTransfer:
            guard let t = FileTransfer.parse(m.payload) else { Stats.shared.bump("file.undecodable"); return }
            switch t.knownOp {
            case .offer?:
                offer(t, from: c, arrived: arrived, now: now)
            case .end?:
                guard let i = incoming[id], i.receiver.transfer == t.transfer else { Stats.shared.bump("file.stray"); return }
                if refusedLocked(arrived, cancels: false) { stop(id, .locked, tellPeer: true); return }
                perform(i.receiver.end(file: t.file, sha256: t.sha256, now: now), i, id: id, now: now)
            case .cancel?:
                if let i = incoming[id], i.receiver.transfer == t.transfer {
                    perform(i.receiver.peerCancelled(t.reason), i, id: id, now: now)
                } else if let o = outgoing[id], o.sender.transfer == t.transfer {
                    perform(o.sender.peerCancelled(t.reason), o, id: id)
                } else if let p = pick, p.id == id, p.transfer == t.transfer {
                    // The device gave up waiting for the panel: it closes.
                    closePick(.cancelled, tellPeer: false)
                }
            case .answer?, .ack?, .done?:
                guard let o = outgoing[id], o.sender.transfer == t.transfer else {
                    if testLog { print("Test files: a \(t.op) from \(name(id)) for no transfer of this Mac's ignored") }
                    return
                }
                // A device's word that came while the Mac read locked moves nothing (the lock stops the transfer).
                if refusedLocked(arrived, cancels: false) { stop(id, .locked, tellPeer: true); return }
                switch t.knownOp {
                case .answer?:
                    perform(o.sender.answered(t, now: now), o, id: id)
                    if outgoing[id] === o, o.sender.phase == .sending || o.sender.phase == .finishing {
                        if testLog { print("Test files: \(name(id)) accepted transfer \(o.sender.transfer)") }
                        publish(o, id: id, .moving)
                        pump(o, id: id)
                    }
                case .ack?:
                    perform(o.sender.acked(file: t.file, offset: t.offset, now: now), o, id: id)
                    if outgoing[id] === o { publish(o, id: id, .moving); pump(o, id: id) }
                default:
                    perform(o.sender.done(t), o, id: id)
                }
            case .pick?:
                pick(t, from: c, arrived: arrived, now: now)
            case .syncList?:
                takeListing(t, from: c, arrived: arrived, now: now)
            case .syncPlan?, .syncAsk?, .picking?:
                break   // the Mac's own words to a device
            case nil:
                if testLog { print("Test files: an op this build does not know from \(name(id)) ignored") }
            }
        case .fileChunk:
            guard let p = FileChunk.unpack(m.payload) else { Stats.shared.bump("file.undecodable"); return }
            guard let i = incoming[id], i.receiver.takesParts else { Stats.shared.bump("file.dropped"); return }
            // A part that came while the Mac read locked, or is handled while it does, writes nothing.
            if refusedLocked(arrived, cancels: false) { stop(id, .locked, tellPeer: true); return }
            perform(i.receiver.part(id: p.id, total: p.total, offset: p.offset, count: p.bytes.count, now: now), i, id: id, now: now,
                    bytes: p.bytes)
            if incoming[id] === i, i.receiver.takesParts { publish(i, id: id, .moving) }
        default:
            break
        }
    }

    /// Listings of the Sill Folder that wait their turn: the newest of each device's.
    private var listings: [ObjectIdentifier: (t: FileTransfer, arrived: LockPolicy.Reading)] = [:]

    /// A device's listing: each has this Mac list its own folder and plan a round, so a device's are taken
    /// SyncPolicy.listSpacing apart. One that comes sooner waits, in the place of any that waits already, and is judged
    /// (the switch, the pairing, the lock) when its turn comes.
    private func takeListing(_ t: FileTransfer, from c: NWConnection, arrived: LockPolicy.Reading, now: Double) {
        let id = ObjectIdentifier(c)
        let wait = folderSync.listWait(id, now: now)
        guard wait > 0 else {
            folderSync.listed(t, from: c, peer: context.peers[id], on: context.sync, locked: refusedLocked(arrived, cancels: false), now: now)
            return
        }
        let first = listings.updateValue((t, arrived), forKey: id) == nil
        guard first else { return }
        queue.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, let next = self.listings.removeValue(forKey: id) else { return }
            self.takeListing(next.t, from: c, arrived: next.arrived, now: Self.clock())
        }
    }

    /// Whether the lock refuses a message that arrived at `arrived` and is handled now (LockPolicy.decide).
    private func refusedLocked(_ arrived: LockPolicy.Reading, cancels: Bool) -> Bool {
        LockPolicy.decide(.files(cancels: cancels), arrived: arrived, now: gate.reading, paired: true,
                          offConsoleView: gate.offConsoleView) != .take
    }

    /// Whether the lock refuses what the Mac would start now (an offer to a device, a pick's panel).
    private var lockedNow: Bool { refusedLocked(gate.reading, cancels: false) }

    private func name(_ id: ObjectIdentifier) -> String { context.peers[id]?.name ?? "a device" }

    // MARK: From a device

    private func offer(_ t: FileTransfer, from c: NWConnection, arrived: LockPolicy.Reading, now: Double) {
        let id = ObjectIdentifier(c)
        guard let transfer = t.transfer else { Stats.shared.bump("file.undecodable"); return }
        let rate = FilePolicy.admits(arrivals: arrivals[id] ?? [], now: now)
        arrivals[id] = rate.kept
        guard let o = FilePolicy.offer(t) else { refuse(transfer, .damaged, to: c); return }
        if t.sync == true { syncOffer(o, from: c, arrived: arrived, now: now); return }
        onOffer?(id)
        let paired = context.peers[id]?.paired == true
        let why = FilePolicy.answer(o, shareFiles: context.share, paired: paired, locked: refusedLocked(arrived, cancels: false),
                                    rateAdmits: rate.taken, runningFromDevice: incoming[id] == nil ? 0 : 1,
                                    runningOnMac: incoming.count, freeSpace: { [self] in testFree ?? store.freeSpace() })
        if let why { refuse(transfer, why, to: c); return }
        cleanOnce(store)
        do { try store.prepare() } catch {
            print("Files: could not make the folder for files from devices (\((error as? FileStore.Failure).map { "\($0)" } ?? "\(error)")).")
            refuse(transfer, (error as? FileStore.Failure)?.reason ?? .cantSave, to: c)
            return
        }
        let i = Incoming(receiver: FileReceiver(offer: o, place: context.place, now: now), connection: c, store: store,
                         device: name(id), started: now, drop: o.drop)
        incoming[id] = i
        if o.drop != nil { onDropOfferAccepted?(id) }
        print(FilesCopy.offeredLine(files: o.files.count, bytes: o.total, device: i.device))
        if testLog { print("Test files: accepted transfer \(transfer) from \(i.device): \(o.files.count) files, \(o.total) bytes") }
        perform(i.receiver.accept(now: now), i, id: id, now: now)
        if incoming[id] === i, i.receiver.takesParts { publish(i, id: id, .moving) }
        running()
    }

    private func refuse(_ transfer: UInt32, _ why: FileReason, to c: NWConnection) {
        sendMessage(.refused(transfer: transfer, reason: why), c)
        refusals.count(why.rawValue)
        if testLog { print("Test files: refused transfer \(transfer) from \(name(ObjectIdentifier(c))): \(why.rawValue)") }
    }

    /// The ledger's actions, in order. A write or a finish that fails skips the rest and stops the
    /// transfer with its reason (FileReceiver's contract).
    private func perform(_ actions: [FileReceiver.Action], _ i: Incoming, id: ObjectIdentifier, now: Double, bytes: Data = Data()) {
        for a in actions {
            switch a {
            case .send(let t):
                if i.drop != nil, onDrop != nil, t.knownOp == .done {
                    i.pendingDone = t
                } else {
                    sendMessage(t, i.connection)
                }
            case .open(let file):
                do { i.staging = try i.store.open(transfer: i.receiver.transfer, file: file) }
                catch { fail(i, id: id, error, now: now); return }
            case .write(_, _, let count):
                guard let s = i.staging, count == bytes.count else { fail(i, id: id, FileStore.Failure.cantSave("no staging file"), now: now); return }
                do { try i.store.write(bytes, to: s) } catch { fail(i, id: id, error, now: now); return }
            case .finish(let file, let sha):
                guard let s = i.staging, let entry = i.receiver.files.first(where: { $0.id == file }) else {
                    fail(i, id: id, FileStore.Failure.cantSave("no staging file"), now: now); return
                }
                i.staging = nil
                var result: FileReceiver.Finish
                if let move = i.sync?[file] {
                    // A Sill Folder file: the bytes the plan named, placed only where the plan saw what it may replace.
                    do {
                        guard sha == move.sha256 else { i.store.discard(s); throw FileStore.Failure.damaged }
                        let placed = try i.store.finishSync(s, size: entry.size, sha256: sha, name: move.target, base: move.base,
                                                            device: i.device, disk: folderSync.disk, away: folderSync.removeAway)
                        result = .kept(move.target)
                        if testLog, !placed { print("Test sync: file \(file) left for the next round (the file there changed)") }
                    }
                    catch let f as FileStore.Failure { result = f == .damaged ? .damaged : .failed(f.reason) }
                    catch { result = .failed(.cantSave) }
                } else {
                    do { result = .kept(try i.store.finish(s, size: entry.size, sha256: sha, name: entry.name, device: i.device)) }
                    catch let f as FileStore.Failure { result = f == .damaged ? .damaged : .failed(f.reason) }
                    catch { result = .failed(.cantSave) }
                }
                if testLog { print("Test files: file \(file) of transfer \(i.receiver.transfer): \(entry.size) bytes, \(Self.word(result))") }
                perform(i.receiver.finished(file, result, now: now), i, id: id, now: now)
                return
            case .deletePartials:
                if let s = i.staging { i.store.discard(s) }
                i.staging = nil
            case .completed(let names):
                print(FilesCopy.savedLine(files: names.count, bytes: i.receiver.totalBytes, device: i.device,
                                          folder: logFolder(i.store), seconds: now - i.started))
                publish(i, id: id, .done, names: names)
                let pendingDone = i.pendingDone
                i.pendingDone = nil
                let dropPoint = i.drop
                let conn = i.connection
                let dest = i.store.destination
                let dev = i.device
                finished(id, i)
                if i.sync != nil { folderSync.ended(id, toDevice: false, reason: nil) }
                if var doneMsg = pendingDone, let drop = dropPoint, let onDrop {
                    onDrop(id, drop, dest, names) { [weak self] outcome in
                        guard let self else { return }
                        self.queue.async {
                            // Files are already kept in `dest`: as long as the peer connection is still listed
                            // and paired, always deliver `done` (with `dropRefused` if the Mac locked or sharing
                            // turned off mid-drop) so the sender never hangs in `.finishing` until stall timeout.
                            guard self.context.peers[id]?.paired == true else { return }
                            if self.refusedLocked(self.gate.reading, cancels: false) {
                                doneMsg.dropRefused = "\(self.context.mac) was locked"
                            } else if !self.context.share {
                                doneMsg.dropRefused = "“Share files with devices” was turned off on \(self.context.mac)"
                            } else {
                                switch outcome {
                                case .droppedInto(let app):
                                    doneMsg.droppedInto = app
                                    print("Files: dropped \(names.count == 1 ? "1 file" : "\(names.count) files") from \(dev) into \(app).")
                                case .refused(let why):
                                    doneMsg.dropRefused = why
                                }
                            }
                            self.sendMessage(doneMsg, conn)
                        }
                    }
                }
            case .stopped(let reason, let byPeer):
                print(FilesCopy.stoppedLine(reason, device: i.device, byPeer: byPeer))
                publish(i, id: id, .stopped(reason, byPeer: byPeer))
                finished(id, i)
                if i.sync != nil { folderSync.ended(id, toDevice: false, reason: reason) }
            }
        }
    }

    private static func word(_ f: FileReceiver.Finish) -> String {
        switch f {
        case .kept: return "kept"
        case .damaged: return "damaged"
        case .failed(let r): return r.rawValue
        }
    }

    /// The destination as the log names it: "Downloads/Sill" for the default, else the folder's own name.
    private func logFolder(_ s: FileStore) -> String {
        s.destination == FileStore.defaultDestination.standardizedFileURL ? "Downloads/Sill" : s.destination.lastPathComponent
    }

    private func fail(_ i: Incoming, id: ObjectIdentifier, _ error: Error, now: Double) {
        let reason = (error as? FileStore.Failure)?.reason ?? .cantSave
        if case FileStore.Failure.cantSave(let detail)? = error as? FileStore.Failure {
            print("Files: could not save a file from \(i.device) (\(detail)).")
        }
        perform(i.receiver.stop(reason, tellPeer: true), i, id: id, now: now)
    }

    /// Both directions of one session stop.
    private func stop(_ id: ObjectIdentifier, _ reason: FileReason, tellPeer: Bool) {
        if let i = incoming[id] { perform(i.receiver.stop(reason, tellPeer: tellPeer), i, id: id, now: Self.clock()) }
        if let o = outgoing[id] { perform(o.sender.stop(reason, tellPeer: tellPeer), o, id: id) }
    }

    private func finished(_ id: ObjectIdentifier, _ i: Incoming) {
        if let s = i.staging { i.store.discard(s); i.staging = nil }
        if incoming[id] === i { incoming[id] = nil }
        running()
    }

    // MARK: The Sill Folder

    /// A device's sync offer (docs/files-sync-plan.md §5): the Mac's switch, the hello, the pairing and the lock, then
    /// only the files its round asked for (FolderSync.admit), then the files' own rules (count, size, room, one transfer
    /// from a device at a time); staged in the folder's hidden `.Sill Incoming`. Not a person's act: no display wakes.
    private func syncOffer(_ o: FilePolicy.Offer, from c: NWConnection, arrived: LockPolicy.Reading, now: Double) {
        let id = ObjectIdentifier(c)
        let peer = context.peers[id]
        var why: FileReason?
        if !context.sync || peer?.takesSync != true { why = .off }
        else if peer?.paired != true { why = .notPaired }
        else if refusedLocked(arrived, cancels: false) { why = .locked }
        let store = FileStore(destination: folderSync.disk.folder)
        if why == nil {
            let fromDevice = incoming[id] != nil ? 1 : 0
            why = FilePolicy.answer(o, shareFiles: true, paired: true, locked: false, rateAdmits: true,
                                    runningFromDevice: fromDevice, runningOnMac: incoming.count,
                                    freeSpace: { [testFree] in testFree ?? store.freeSpace() })
        }
        let moves = why == nil ? folderSync.admit(o, from: id) : nil
        if why == nil, moves == nil { why = .declined }
        if let why { refuse(o.transfer, why, to: c); return }
        cleanOnce(store)
        do { try store.prepare() } catch {
            refuse(o.transfer, (error as? FileStore.Failure)?.reason ?? .cantSave, to: c)
            folderSync.ended(id, toDevice: false, reason: FileReason.cantSave.rawValue)
            return
        }
        let i = Incoming(receiver: FileReceiver(offer: o, place: SyncPolicy.folderName, now: now), connection: c, store: store,
                         device: name(id), started: now)
        i.sync = moves
        incoming[id] = i
        if testLog { print("Test sync: accepted the sync transfer \(o.transfer) from \(i.device): \(o.files.count) files, \(o.total) bytes") }
        perform(i.receiver.accept(now: now), i, id: id, now: now)
        if incoming[id] === i && i.receiver.takesParts { publish(i, id: id, .moving) }
        running()
    }

    /// The Mac's Sill Folder files to a device (FolderSync's round): each still what the plan saw, offered with its
    /// bytes' SHA-256 and what it may replace on the device. False when nothing was offered (a transfer to that device
    /// runs, the switch, the files changed meanwhile).
    private func offerSync(_ moves: [SyncMove], to c: NWConnection) -> Bool {
        let id = ObjectIdentifier(c)
        let peer = context.peers[id]
        guard context.sync, peer?.takesSync == true, peer?.paired == true, !lockedNow, outgoing[id] == nil else { return false }
        let disk = folderSync.disk
        var urls: [URL] = [], picked: [SyncMove] = []
        for m in moves where disk.state(m.name) == .file(m.sha256) {
            urls.append(disk.folder.appendingPathComponent(m.name, isDirectory: false)); picked.append(m)
        }
        guard !picked.isEmpty else { return false }
        var seen = Set<UInt32>(), ids: [UInt32] = []
        while ids.count < picked.count {
            let n = UInt32.random(in: 1 ... .max)
            if seen.insert(n).inserted { ids.append(n) }
        }
        let files = zip(ids, picked).map { FileTransfer.File(id: $0, name: $1.target, size: $1.size, sha256: $1.sha256, base: $1.base ?? "") }
        let number = UInt32.random(in: 1 ... .max)
        let message = FileTransfer.syncOffer(transfer: number, files: files)
        guard message.payload != nil else { return false }
        let now = Self.clock()
        let o = Outgoing(sender: FileSender(transfer: number, files: files.map { FileSender.Entry(id: $0.id, size: $0.size) }, now: now),
                         connection: c, urls: urls, files: files, device: name(id), started: now)
        o.sync = true
        outgoing[id] = o
        sendMessage(message, c)
        publish(o, id: id, FilesMenu.Transfer.State.waiting)
        if testLog { print("Test sync: offered the sync transfer \(number) to \(o.device): \(files.count) files") }
        running()
        return true
    }

    // MARK: To a device

    /// A device's pick (its Get Files): FilePolicy.takesPick, then the Open panel (`onPick`); refused with a
    /// `cancel` that says why. A person at the device (DisplayWake).
    private func pick(_ t: FileTransfer, from c: NWConnection, arrived: LockPolicy.Reading, now: Double) {
        let id = ObjectIdentifier(c)
        guard let transfer = t.transfer else { Stats.shared.bump("file.undecodable"); return }
        // Picks count against the offers' rate: a flood of picks costs nothing more than one of offers.
        let rate = FilePolicy.admits(arrivals: arrivals[id] ?? [], now: now)
        arrivals[id] = rate.kept
        onOffer?(id)
        let peer = context.peers[id]
        var why = FilePolicy.takesPick(helloFiles: peer?.takesFiles == true ? FilePolicy.deviceTakes : nil, paired: peer?.paired == true,
                                       locked: refusedLocked(arrived, cancels: false), shareFiles: context.share && context.gives,
                                       sendingToDevice: personSending(id), panelUp: pick != nil, lastClosed: pickClosed[id], now: now)
        if why == nil, !rate.taken { why = .rate }
        if let why {
            sendMessage(.cancel(transfer: transfer, reason: why), c)
            refusals.count(why.rawValue)
            if testLog { print("Test files: refused the pick \(transfer) of \(name(id)): \(why.rawValue)") }
            return
        }
        pick = Pick(connection: c, transfer: transfer, at: now)
        print(FilesCopy.pickLine(device: name(id)))
        onPick?(id, transfer)
        running()
    }

    /// The pick's panel closes without an answer (its time, the device gone, a lock, the switch): the device is
    /// told why, the panel's owner to close it.
    private func closePick(_ reason: FileReason, tellPeer: Bool) {
        guard let p = pick else { return }
        pick = nil
        pickClosed[p.id] = Self.clock()
        // Its time is a reason a device from before it does not know: it shows these words as they are.
        let message = reason == .tookTooLong ? FilesCopy.wireLine(reason, mac: context.mac) : nil
        if tellPeer { sendMessage(.cancel(transfer: p.transfer, reason: reason, message: message), p.connection) }
        if reason == .tookTooLong { print(FilesCopy.notOfferedLine(reason.rawValue, device: name(p.id))) }
        if testLog { print("Test files: the pick of \(name(p.id)) closed: \(reason.rawValue)") }
        onPickClosed?(p.id, p.transfer)
        running()
    }

    /// Whether a person's transfer to device `id` runs (a Sill Folder one gives way: `yieldSync`).
    private func personSending(_ id: ObjectIdentifier) -> Bool { outgoing[id].map { !$0.sync } ?? false }

    /// A person's files to device `id` go first: a Sill Folder transfer to it stops (the device told `busy`), and its
    /// round ends; the device lists again once the folder's look or the round's ask says so.
    private func yieldSync(_ id: ObjectIdentifier) {
        guard let o = outgoing[id], o.sync else { return }
        if testLog { print("Test sync: the sync transfer \(o.sender.transfer) to \(o.device) gave way to a person's files") }
        perform(o.sender.stop(.busy, tellPeer: true), o, id: id)
    }

    /// The Mac's items as they go (FilesMenu.sends): with a document saved as a package among them, each such
    /// package is zipped first, off this queue (`FileItems.zip`), and the offer follows with the .zip files, which go
    /// when the transfer ends; otherwise the offer at once (whose rules refuse an app, a folder or anything else).
    private func prepare(_ urls: [URL], to c: NWConnection, pick transfer: UInt32?) {
        let kinds = urls.map(FileItems.kind)
        let peer = context.peers[ObjectIdentifier(c)]
        let allowed = FilePolicy.macOffers(helloFiles: (peer?.takesFiles ?? false) ? FilePolicy.deviceTakes : nil, paired: peer?.paired == true,
                                           locked: lockedNow, shareFiles: context.share,
                                           sendingToDevice: personSending(ObjectIdentifier(c))) == nil
        guard allowed, kinds.contains(.package), !kinds.contains(where: { FilesMenu.sends($0) == .refused }) else {
            offer(urls, to: c, pick: transfer)
            return
        }
        if testLog { print("Test files: zipping \(kinds.filter { $0 == .package }.count) of \(urls.count) items for \(name(ObjectIdentifier(c)))") }
        let into = zipFolder
        DispatchQueue.global(qos: .utility).async { [self] in
            var temps: [URL] = []
            var ready: [URL]? = []
            for (url, kind) in zip(urls, kinds) {
                guard kind == .package else { ready?.append(url); continue }
                guard let made = FileItems.zip(url, into: into) else { ready = nil; break }
                temps.append(made.deletingLastPathComponent())
                ready?.append(made)
            }
            queue.async { [self] in
                guard let ready else {
                    Self.remove(temps)
                    refuseOffer(urls, to: c, pick: transfer, .cantRead)
                    return
                }
                offer(ready, to: c, pick: transfer, temps: temps)
            }
        }
    }

    /// The Mac's files not offered (`why`): the device told when it asked (its pick), the log, and Sill's menu.
    private func refuseOffer(_ urls: [URL], to c: NWConnection, pick transfer: UInt32?, _ why: FileReason) {
        let id = ObjectIdentifier(c)
        if let transfer { sendMessage(.cancel(transfer: transfer, reason: why), c) }
        print(FilesCopy.notOfferedLine(why.rawValue, device: name(id)))
        if testLog { print("Test files: not offered to \(name(id)): \(why.rawValue)") }
        if !urls.isEmpty {
            onTransfer?(id, FilesMenu.Transfer(way: .toDevice, device: name(id), names: urls.map { FileNames.clean($0.lastPathComponent) },
                                               total: 0, state: .stopped(why.rawValue, byPeer: false)))
        }
    }

    /// The Mac's offer to a device: its files' sizes (regular files only: a folder or a file that cannot be read
    /// refuses the whole offer, as the device's own does), the rules, then the offer. `temps`: the folders of the
    /// .zip files `prepare` made, deleted when the transfer ends or is not offered.
    private func offer(_ urls: [URL], to c: NWConnection, pick transfer: UInt32?, temps: [URL] = []) {
        let id = ObjectIdentifier(c)
        let now = Self.clock()
        let peer = context.peers[id]
        let refusal: (FileReason) -> Void = { [self] why in
            Self.remove(temps)
            refuseOffer(urls, to: c, pick: transfer, why)
        }
        yieldSync(id)
        if let why = FilePolicy.macOffers(helloFiles: peer?.takesFiles == true ? FilePolicy.deviceTakes : nil, paired: peer?.paired == true,
                                          locked: lockedNow, shareFiles: context.share, sendingToDevice: outgoing[id] != nil) {
            refusal(why); return
        }
        guard !urls.isEmpty else { refusal(.nothingChosen); return }
        var sizes: [UInt64] = []
        for url in urls {
            guard let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), v.isRegularFile == true,
                  let size = v.fileSize, size >= 0, FileManager.default.isReadableFile(atPath: url.path) else { refusal(.cantRead); return }
            sizes.append(UInt64(size))
        }
        let total = sizes.reduce(UInt64(0)) { $0 &+ $1 }
        guard sizes.count <= FilePolicy.maxFiles else { refusal(.tooMany); return }
        guard total <= FilePolicy.maxBytes else { refusal(.tooBig); return }
        var seen = Set<UInt32>(), ids: [UInt32] = []
        while ids.count < sizes.count {
            let n = UInt32.random(in: 1 ... .max)
            if seen.insert(n).inserted { ids.append(n) }
        }
        let files = zip(urls, zip(ids, sizes)).map { url, f in FileTransfer.File(id: f.0, name: FileNames.clean(url.lastPathComponent), size: f.1) }
        let number = transfer ?? UInt32.random(in: 1 ... .max)
        let message = FileTransfer.offer(transfer: number, files: files, asked: transfer == nil ? nil : true)
        guard message.payload != nil else { refusal(.tooMany); return }
        let o = Outgoing(sender: FileSender(transfer: number, files: files.map { FileSender.Entry(id: $0.id, size: $0.size) }, now: now),
                         connection: c, urls: urls, files: files, device: name(id), started: now)
        o.temps = temps
        outgoing[id] = o
        sendMessage(message, c)
        publish(o, id: id, .waiting)
        print(FilesCopy.offeringLine(files: files.count, bytes: total, device: o.device))
        if testLog { print("Test files: offered transfer \(number) to \(o.device): \(files.count) files, \(total) bytes\(transfer == nil ? "" : ", asked")") }
        running()
    }

    /// The window to this device now (FileFlow.window): away, the person's last input, its link.
    private func window(_ id: ObjectIdentifier, _ c: NWConnection) -> Int {
        let peer = context.peers[id]
        let active = FileFlow.active(lastInput: lastInput(c), now: Self.clock())
        return FileFlow.window(away: peer?.away == true, active: active, linkBehind: peer?.linkBehind == true)
    }

    /// Whatever may go now: the sender's next part (one at a time: the server holds it until the link allows and
    /// says when it went, `room`) or a file's end, within the window.
    private func pump(_ o: Outgoing, id: ObjectIdentifier) {
        while outgoing[id] === o, !o.awaitingRoom {
            guard let action = o.sender.next(window: window(id, o.connection)) else { return }
            switch action {
            case .sendPart(let file, let offset, let count):
                guard let bytes = read(o, file: file, offset: offset, count: count) else {
                    perform(o.sender.stop(.cantRead, tellPeer: true), o, id: id)
                    return
                }
                let size = o.files.first { $0.id == file }?.size ?? 0
                let part = StreamMessage(kind: .fileChunk, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                         payload: FileChunk.pack(id: file, name: "", total: size, offset: offset, bytes: bytes))
                o.awaitingRoom = true
                sendPart(part.serialized(), o.connection)
            case .sendEnd(let file):
                let digest = Base64URL.encode(Data(o.hash.finalize()))
                o.hash = SHA256()
                if let r = o.reading { try? r.handle.close() }
                o.reading = nil
                sendMessage(.end(transfer: o.sender.transfer, file: file, sha256: digest), o.connection)
            case .send, .completed, .stopped:
                return   // only `next`'s two come here
            }
        }
    }

    /// `count` bytes of file `id` from `offset`, read in order (a file is opened at its first part and closed
    /// after its last), hashed; nil when they cannot be read whole (the file shrank, or went).
    private func read(_ o: Outgoing, file id: UInt32, offset: UInt64, count: Int) -> Data? {
        guard let index = o.files.firstIndex(where: { $0.id == id }) else { return nil }
        if o.reading?.index != index {
            if let r = o.reading { try? r.handle.close() }
            o.reading = nil
            let handle: FileHandle
            if o.sync {
                // A Sill Folder file: never through a link, on its way or at its end.
                let fd = folderSync.disk.open(url: o.urls[index])
                guard fd >= 0 else { return nil }
                handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            } else {
                guard let h = try? FileHandle(forReadingFrom: o.urls[index]) else { return nil }
                handle = h
            }
            o.reading = (index, handle, 0)
        }
        guard var r = o.reading, r.at == offset,
              let data = try? r.handle.read(upToCount: count), data.count == count else { return nil }
        r.at += UInt64(count)
        o.reading = r
        o.hash.update(data: data)
        return data
    }

    /// The sender's actions but `next`'s: its kind 49s (a cancel), its end.
    private func perform(_ actions: [FileSender.Action], _ o: Outgoing, id: ObjectIdentifier) {
        for a in actions {
            switch a {
            case .send(let t):
                sendMessage(t, o.connection)
            case .sendPart, .sendEnd:
                break   // only from `next`, in `pump`
            case .completed:
                print(FilesCopy.sentLine(files: o.files.count, bytes: o.sender.totalBytes, device: o.device, seconds: Self.clock() - o.started))
                publish(o, id: id, .done)
                finished(id, o)
                if o.sync { folderSync.ended(id, toDevice: true, reason: nil) }
            case .stopped(let reason, let byPeer):
                print(FilesCopy.stoppedLine(reason, device: o.device, byPeer: byPeer, toDevice: true))
                publish(o, id: id, .stopped(reason, byPeer: byPeer))
                finished(id, o)
                if o.sync { folderSync.ended(id, toDevice: true, reason: reason) }
            }
        }
    }

    private func finished(_ id: ObjectIdentifier, _ o: Outgoing) {
        if let r = o.reading { try? r.handle.close() }
        o.reading = nil
        Self.remove(o.temps)
        o.temps = []
        if outgoing[id] === o { outgoing[id] = nil }
        running()
        if !o.sync { folderSync.personDone(id) }
    }

    // MARK: Sill's menu

    /// The Mac's transfer to a device as Sill's menu shows it; a move only at a whole percent more.
    private func publish(_ o: Outgoing, id: ObjectIdentifier, _ state: FilesMenu.Transfer.State) {
        let t = FilesMenu.Transfer(way: .toDevice, device: o.device, names: o.files.map(\.name), done: o.sender.ackedTotal,
                                   total: o.sender.totalBytes, state: state)
        if state == .moving { guard t.percent != o.shown else { return } }
        o.shown = state == .moving ? t.percent : -1
        onTransfer?(id, t)
    }

    /// A device's transfer to the Mac as Sill's menu shows it (`names`: as kept, once done).
    private func publish(_ i: Incoming, id: ObjectIdentifier, _ state: FilesMenu.Transfer.State, names: [String]? = nil) {
        let t = FilesMenu.Transfer(way: .fromDevice, device: i.device, names: names ?? i.receiver.files.map(\.name),
                                   done: i.receiver.bytesWritten, total: i.receiver.totalBytes, state: state,
                                   place: i.receiver.place, folder: names == nil ? nil : i.store.destination)
        if state == .moving { guard t.percent != i.shown else { return } }
        i.shown = state == .moving ? t.percent : -1
        onTransfer?(id, t)
    }

    /// The .zip files' folders, gone.
    private static func remove(_ folders: [URL]) {
        for f in folders { try? FileManager.default.removeItem(at: f) }
    }

    // MARK: The clock

    /// Once a second while a transfer runs or a pick waits: no answer, no progress (FileReceiver.tick,
    /// FileSender.tick), the pick's panel past its time (FilePolicy.panelLimit).
    private func running() {
        let count = incoming.count + outgoing.count
        onRunning?(count)
        if count == 0, pick == nil { timer?.cancel(); timer = nil; return }
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(200))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            let now = Self.clock()
            for (id, i) in self.incoming { self.perform(i.receiver.tick(now: now), i, id: id, now: now) }
            for (id, o) in self.outgoing {
                self.perform(o.sender.tick(now: now), o, id: id)
                if self.outgoing[id] === o { self.pump(o, id: id) }
            }
            if let p = self.pick, now - p.at >= self.panelLimit { self.closePick(.tookTooLong, tellPeer: true) }
        }
        timer = t
        t.resume()
    }

    // MARK: Test hooks

    /// TEST ONLY, honoured only by a test host (DoorPolicy.isTestHost): SILL_TEST_FILES_DIR (the folder; a
    /// synthetic host's default is its own under $TMPDIR, never ~/Downloads), SILL_TEST_FILES_LOG=1,
    /// SILL_TEST_FILES_FREE=<bytes>, SILL_TEST_FILES_PICK=<path>[:<path>…] (a device's pick answered with these
    /// files, no Open panel, and the list says `files` 2; each time one line says where the panel would be: PickPanel),
    /// SILL_TEST_FILES_PICK_WAIT=<s> with it (answered after s seconds, the Desktop shown meanwhile as for the panel and the
    /// device told; `none`: never, as a panel nobody uses), SILL_TEST_FILES_PICK_VIEW=<what> (what streams, as though:
    /// PickPanel.testView) and SILL_TEST_FILES_OFFER='<s> <path>[:<path>…]' (s seconds after a device whose hello takes
    /// files connects, the host offers it these files, as Sill's menu would). Their names are in TestHooks, which says when
    /// one is ignored.
    struct Hooks: Equatable {
        var folder: URL?
        var log = false
        var free: UInt64?
        var pick: [URL]?
        /// How long the pick waits, `.infinity` for `none`; nil: answered at once, nothing shown for it.
        var pickWait: Double?
        var pickView: String?
        var offer: (seconds: Double, urls: [URL])?
        /// SILL_TEST_SYNC_DIR (docs/files-sync-plan.md §7): the Sill Folder on, in this folder.
        var sync: URL?
        /// SILL_TEST_SYNC_FLAT=1 with it (docs/files-sync-plan.md §11): the host says `sync` 1 and syncs the top level
        /// alone with every device, as a Mac before folders.
        var syncFlat = false
        var lines: [String] = []

        static func == (a: Hooks, b: Hooks) -> Bool {
            a.folder == b.folder && a.log == b.log && a.free == b.free && a.pick == b.pick && a.sync == b.sync && a.syncFlat == b.syncFlat
                && a.pickWait == b.pickWait && a.pickView == b.pickView
                && a.offer?.seconds == b.offer?.seconds && a.offer?.urls == b.offer?.urls && a.lines == b.lines
        }
    }

    static func testHooks(testHost: Bool, synthetic: Bool, environment env: [String: String]) -> Hooks {
        var h = Hooks()
        if synthetic {
            // A synthetic host never writes into this Mac's Downloads.
            let tmp = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            h.folder = tmp.appendingPathComponent("sill-test-files-\(getpid())", isDirectory: true)
        }
        guard testHost else { return h }
        var dir = false
        if let d = env["SILL_TEST_FILES_DIR"], !d.isEmpty { h.folder = URL(fileURLWithPath: d, isDirectory: true); dir = true }
        h.log = env["SILL_TEST_FILES_LOG"] == "1"
        if let free = env["SILL_TEST_FILES_FREE"], let n = UInt64(free) { h.free = n }
        let paths = { (s: Substring) in s.split(separator: ":").map { URL(fileURLWithPath: String($0)) } }
        if let p = env["SILL_TEST_FILES_PICK"], !p.isEmpty { h.pick = paths(Substring(p)) }
        if h.pick != nil, let w = env["SILL_TEST_FILES_PICK_WAIT"] {
            h.pickWait = w == "none" ? .infinity : Double(w).flatMap { $0 >= 0 && $0 < 600 ? $0 : nil }
        }
        if h.pick != nil, let v = env["SILL_TEST_FILES_PICK_VIEW"], !v.isEmpty { h.pickView = v }
        if let o = env["SILL_TEST_FILES_OFFER"], let space = o.firstIndex(of: " "), let s = Double(o[..<space]), s >= 0 {
            let urls = paths(o[o.index(after: space)...])
            if !urls.isEmpty { h.offer = (s, urls) }
        }
        if let d = env["SILL_TEST_SYNC_DIR"], !d.isEmpty {
            h.sync = URL(fileURLWithPath: d, isDirectory: true)
            h.syncFlat = env["SILL_TEST_SYNC_FLAT"] == "1"
            h.lines.append("Test sync: the Sill Folder on, in \(d) (its index in \(d).index, removed files in \(d).removed, never the Trash)"
                           + (h.syncFlat ? ", its top level alone (sync 1)" : ""))
        }
        // One line, only when one of them is set: a host's output is otherwise what it was (the CLI's stdout).
        if dir || h.log || h.free != nil || h.pick != nil || h.offer != nil {
            var line = "Test files: folder \(h.folder?.path ?? "default")\(h.log ? ", each decision logged" : "")\(h.free.map { ", free space \($0) bytes" } ?? "")"
            if let p = h.pick {
                line += ", a pick answered with \(p.count == 1 ? "1 file" : "\(p.count) files")"
                if let w = h.pickWait { line += w == .infinity ? " never" : " after \(w) s" }
                if let v = h.pickView { line += ", as though \(v)" }
            }
            if let o = h.offer { line += ", \(o.urls.count == 1 ? "1 file" : "\(o.urls.count) files") offered \(o.seconds) s after a device connects" }
            h.lines.append(line)
        }
        return h
    }
}

/// What one of the Mac's items is, for FilesMenu.sends (the Open panel's delegate, a drop on Sill's icon, the hub), and a
/// document saved as a package zipped to go as one file.
package enum FileItems {
    /// A regular file, an app, a document saved as a package, a folder, or anything else (what cannot be read too).
    package static func kind(_ url: URL) -> FilesMenu.MacItem {
        guard let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isPackageKey, .isApplicationKey, .contentTypeKey])
        else { return .other }
        if v.isRegularFile == true { return .file }
        if v.isApplication == true || v.contentType?.conforms(to: .application) == true { return .app }
        if v.isPackage == true { return .package }
        if v.isDirectory == true { return .folder }
        return .other
    }

    /// The folder the .zip files are made in: Sill's own under the temporary folder, one folder a package.
    static var zipFolder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Sill Packages", isDirectory: true) }

    /// A .zip of the package at `url`, named as it is with .zip after (FilesMenu.zipName), in a new folder of its own
    /// under `root`; nil when it could not be made. NSFileCoordinator's `forUploading` read makes the archive (the
    /// one Finder's Compress makes); it is moved out before the coordinator deletes it.
    static func zip(_ url: URL, into root: URL) -> URL? {
        let fm = FileManager.default
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard (try? fm.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return nil }
        let dest = folder.appendingPathComponent(FilesMenu.zipName(url.lastPathComponent))
        var made = false
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [.forUploading], error: &error) { zipped in
            made = (try? fm.moveItem(at: zipped, to: dest)) != nil || (try? fm.copyItem(at: zipped, to: dest)) != nil
        }
        guard made, error == nil else { try? fm.removeItem(at: folder); return nil }
        return dest
    }
}
