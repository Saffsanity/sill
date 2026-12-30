import Foundation
import Network
import CryptoKit
// In the app StreamProtocol is its own module; the device-files check compiles this file with
// StreamProtocol's sources and the Mac's FileHub as one module, where there is nothing to import.
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// This device's files to and from the Mac (docs/files-plan.md §8): the session's one outgoing transfer and
/// its one incoming one, on a queue of their own (`sill.files`), never the main thread. The person picks files (the Files picker),
/// photos (the Photos picker) or shares one into Sill (StreamClient+Files hands them here as `Source`s);
/// their sizes are read first, off this queue (an iCloud file downloads then, under NSFileCoordinator),
/// then the offer goes and, once the Mac accepts, the parts: 64 KiB at a time, read from the file in
/// place and never whole, hashed as they go, each file's end with its SHA-256. The sender's ledger
/// (FileSender) decides what goes, within the acknowledgement window (FileFlow.window: the person using
/// the stream, away from home, the link behind); SessionLink's uplink ledger hands a file's message
/// only into what the person's input, pings and stats leave, and never while a move's fence or hold
/// stands (`sendFile`). So nothing waits anywhere beyond one part, and a tap waits behind at most a
/// window. A transfer belongs to the connection it was offered on: that connection no longer being the
/// session's (a move, the session's end) ends it `lost`, and the Mac deletes what was partial.
///
/// From the Mac (docs/files-plan.md §5.4, §8.4): an offer the person did not ask for waits for Accept or
/// Decline while Ask Before Receiving Files is on (FilePolicy.deviceAnswers); one that answers this device's own
/// pick (FilePolicy.askedFor: its transfer, in time) is taken at once. Its parts are written as they come, 64 KiB
/// at a time, under Sill's own name in a staging folder (`DeviceInbox`), hashed, acknowledged (the Mac's window
/// moves on), and each file, once whole and its size and SHA-256 are the Mac's, is protected and moved into
/// Documents › From ‹Mac› under a free name. What was partial goes at every stop and at launch.
///
/// Threading: everything on `queue`, but the sizes' reading (a global queue, so a slow iCloud download
/// never holds a cancel up). `onSnapshot` and `onIncoming` come on `queue`; the client hops to the main thread.
/// Foundation, Network and CryptoKit only: checked with swiftc against the Mac's own FileHub on loopback
/// (Tests/checks/device-files).
final class DeviceFiles: @unchecked Sendable {
    /// A file the person picked, dropped or shared, as the outbox reads it.
    struct Source: Equatable {
        /// Where it is: a security-scoped URL from the Files picker or the share sheet (`scoped`), or a
        /// copy of Sill's own (`ownCopy`: a photo's file, an Inbox copy) that is deleted once the transfer
        /// ends, whatever its end.
        let url: URL
        /// Its name as the Mac is told (the Mac cleans it: FileNames).
        let name: String
        var scoped = false
        var ownCopy = false
        /// Its type identifier, informational only.
        var type: String?

        init(url: URL, name: String, scoped: Bool = false, ownCopy: Bool = false, type: String? = nil) {
            self.url = url; self.name = name; self.scoped = scoped; self.ownCopy = ownCopy; self.type = type
        }
    }

    /// What the client knows of the session, pushed at each change (main thread).
    struct Context: Equatable {
        /// The session runs through the remote door.
        var away = false
        /// The Mac reports this device's link behind or stalled (kind 16's `link`).
        var linkBehind = false
        /// Ask Before Receiving Files (the device's switch, on unless turned off).
        var askBefore = true
        /// The Mac's name: its files go into Documents › From ‹Mac›.
        var mac = ""
        /// Sync the Sill Folder: the device's switch (it takes the Mac's sync offers only while on).
        var syncOn = false
        /// The Sill Folder syncs now (SyncPolicy.deviceSyncs: both switches, connected, unlocked, paired).
        var syncs = false
        /// How deep it lists for this Mac (SyncPolicy.depth of its list's `sync`): folders inside it too only with a Mac
        /// that takes them.
        var syncDepth = 1
    }

    /// The Sill Folder as the Files rows show it (docs/files-sync-plan.md).
    struct SyncStatus: Equatable {
        /// A round runs: a listing went, or files move.
        var running = false
        /// The Mac refused the last listing, why (FileReason's raw value).
        var refusal: String?
        /// How many items the device's folder left out at its last listing, and the Mac's at its plan.
        var skipped: Int?
        /// The folder could not be made or read, or its token: no listing goes until it can.
        var unreadable = false
        /// How many files and folders (the device's and the Mac's) could not be read now and were left out of the last round.
        var unread = 0
    }

    /// The outgoing transfer as the chip and the rows show it (FilesCopy+Device.swift, pure).
    typealias Snapshot = OutgoingFiles

    /// The one outgoing transfer, once its sizes are read.
    private final class Outgoing {
        let serial: Int
        let connection: NWConnection
        let sources: [Source]
        let files: [FileTransfer.File]
        var sender: FileSender
        /// A message that found no room: it goes first once there is.
        var held: Data?
        /// The file being read, its handle, and how far.
        var reading: (index: Int, handle: FileHandle, at: UInt64)?
        var hash = SHA256()
        var snapshot: Snapshot
        var published = 0.0
        /// A Sill Folder transfer: read through `O_NOFOLLOW`, never on the chip.
        var sync = false

        init(serial: Int, connection: NWConnection, sources: [Source], files: [FileTransfer.File], sender: FileSender, snapshot: Snapshot) {
            self.serial = serial; self.connection = connection; self.sources = sources; self.files = files
            self.sender = sender; self.snapshot = snapshot
        }
    }

    /// While the sizes are read.
    private struct Preparing {
        let serial: Int
        let connection: NWConnection
        let sources: [Source]
        var snapshot: Snapshot
    }

    /// A transfer from the Mac, once it is offered.
    private final class Incoming {
        let serial: Int
        let connection: NWConnection
        var receiver: FileReceiver
        var part: DeviceInbox.Part?
        var snapshot: IncomingFiles
        let folder: URL
        var published = 0.0
        /// A Sill Folder transfer: each file's move (where it goes, what it may replace), never on a person's chip.
        var sync: [UInt32: SyncMove]?
        /// The same as the folder's notices follow it (SyncNotices.Moving), and when they last heard of it.
        var moving: SyncNotices.Moving?
        var movingSaid = -Double.infinity

        init(serial: Int, connection: NWConnection, receiver: FileReceiver, snapshot: IncomingFiles, folder: URL) {
            self.serial = serial; self.connection = connection; self.receiver = receiver; self.snapshot = snapshot; self.folder = folder
        }
    }

    /// This device's own pick (Get Files), until the Mac answers it.
    private struct Pick {
        let transfer: UInt32
        let at: Double
        let connection: NWConnection
        let serial: Int
    }

    let queue = DispatchQueue(label: "sill.files", qos: .utility)
    private let link: SessionLink
    private let inbox: DeviceInbox
    private var context = Context()
    private var preparing: Preparing?
    private var out: Outgoing?
    private var inn: Incoming?
    private var pick: Pick?
    private var serials = 0
    private var inSerials = 0
    private var timer: DispatchSourceTimer?
    /// The scoped URLs this transfer opened (`startAccessingSecurityScopedResource`), closed at its end.
    private var accessing: [URL] = []
    /// The transfer as the chip shows it, at each change (throttled to `publishEvery` while parts go).
    /// On `queue`.
    var onSnapshot: ((Snapshot) -> Void)?
    /// A send dropped because another transfer runs (`send`'s race with its start), on `queue`.
    var onDropped: (() -> Void)?
    /// The transfer from the Mac as the chip shows it, at each change (throttled to `publishEvery` while parts
    /// come). On `queue`.
    var onIncoming: ((IncomingFiles) -> Void)?
    /// TEST ONLY (the device-files check): the window, instead of FileFlow's.
    var windowOverride: Int?
    /// The Sill Folder's state, at each change. On `queue`.
    var onSync: ((SyncStatus) -> Void)?
    /// What the Sill Folder's sync did, as it happens, for the notices over the picture (SyncNotices). On `queue`.
    var onSyncEvents: (([SyncNotices.Event]) -> Void)?
    /// The folder's files on their way here, at most every `movingEvery`, and nil once none are. On `queue`.
    var onSyncMoving: ((SyncNotices.Moving?) -> Void)?
    /// A round found nothing for this device to do. On `queue`.
    var onSyncSettled: (() -> Void)?
    /// The Sill Folder (Documents › Sill Folder) and its round on this side.
    private let syncDisk: SyncDisk
    private let syncRemoved: URL
    /// The connection this device listed its folder on: the Mac's sync messages are taken only on it.
    private var syncConnection: NWConnection?
    /// When the listing in flight went; the folder's signature and the time at the last listing; a listing again after.
    private var syncSentAt: Double?
    private var syncSignature: Int?
    private var syncListedAt = 0.0
    private var syncRetryAt: Double?
    /// Each file of the last listing, by its path (a send step's size), and what it left out and could not read.
    private var syncLast: [String: SyncEntry] = [:]
    /// How deep the last listing went: a step's or an offer's path deeper than it is refused.
    private var syncListedDepth = 1
    /// The files kept twice whose halves are still on their way, for the notices: the keys of their old names (the Mac's
    /// version comes under one), and the paths this device's took (each goes to the Mac). Each goes as its half is over: another
    /// plan may come first.
    private var syncKeptTwice = (keys: Set<String>(), copies: Set<String>())
    private var syncListed = (skipped: 0, unread: 0)
    private var syncTimer: DispatchSourceTimer?
    private var syncStatus = SyncStatus()
    /// How often the chip's percentage moves at most.
    static let publishEvery = 0.1
    /// How often the Sill Folder's notices hear of its files on their way.
    static let movingEvery = 0.5
    /// How often the clock looks while a transfer runs: no answer, no progress, a fence or hold over.
    static let tickEvery = 0.25

    /// `inbox`: where files from the Mac are staged and kept (the app's: SillDocuments; a check's, its own folder).
    init(link: SessionLink, inbox: DeviceInbox = DeviceInbox(staging: SillDocuments.incoming, folder: SillDocuments.fromMac),
         syncFolder: URL = SillDocuments.syncFolder, syncRemoved: URL = SillDocuments.syncRemoved) {
        self.link = link
        self.inbox = inbox
        syncDisk = SyncDisk(folder: syncFolder)
        self.syncRemoved = syncRemoved
        link.onRoom = { [weak self] in self?.roomCame() }
    }

    private static func clock() -> Double { ProcessInfo.processInfo.systemUptime }

    // MARK: From the main thread

    /// The session's context: away from home, the link behind.
    func update(_ new: Context) {
        queue.async { [self] in
            let was = context.syncs
            context = new
            if new.syncs != was { syncSwitched() }
        }
    }

    /// Sends `sources` to the Mac on the session's connection `connection` as one transfer: their sizes
    /// first, then the offer. Refused (the snapshot says why) while another runs.
    func send(_ sources: [Source], on connection: NWConnection) {
        queue.async { [self] in start(sources, on: connection) }
    }

    /// The person's Cancel (the chip's): the Mac is told, what it had is deleted there.
    func cancel() {
        queue.async { [self] in
            if var p = preparing {
                preparing = nil
                p.snapshot.phase = .stopped(reason: FileReason.cancelled.rawValue, message: nil, byPeer: false, name: nil)
                p.snapshot.since = Self.clock()
                cleanUp(p.sources)
                onSnapshot?(p.snapshot)
                return
            }
            guard let o = out else { return }
            perform(o.sender.stop(.cancelled, tellPeer: true), o)
        }
    }

    /// This end stops the transfer: the session ended (`lost`, the Mac not told: its connection's end
    /// tells it), Sill left the screen for good (`background`).
    func stop(_ reason: FileReason, tellPeer: Bool) {
        queue.async { [self] in
            if var p = preparing {
                preparing = nil
                p.snapshot.phase = .stopped(reason: reason.rawValue, message: nil, byPeer: false, name: nil)
                p.snapshot.since = Self.clock()
                cleanUp(p.sources)
                onSnapshot?(p.snapshot)
            }
            if let i = inn { perform(i.receiver.stop(reason, tellPeer: tellPeer), i) }
            if pick != nil { endPick(reason.rawValue, byPeer: false, tellPeer: tellPeer) }
            guard let o = out else { return }
            perform(o.sender.stop(reason, tellPeer: tellPeer), o)
        }
    }

    /// Get Files from ‹Mac›…: this device asks the Mac for its files (a `pick`; the Mac shows its Open panel).
    /// Nothing while another transfer from the Mac runs or a pick waits (the row is disabled then).
    func pickFiles(on connection: NWConnection) {
        queue.async { [self] in
            let transfer = UInt32.random(in: 1 ... .max)
            if pick == nil { yieldSync(outgoing: false) }
            guard pick == nil, inn == nil, let payload = FileTransfer.pick(transfer: transfer).payload else { return }
            inSerials += 1
            let now = Self.clock()
            pick = Pick(transfer: transfer, at: now, connection: connection, serial: inSerials)
            link.send(Self.message(.fileTransfer, payload))
            onIncoming?(IncomingFiles(serial: inSerials, phase: .picking, names: [], total: 0, written: 0, since: now, asked: true))
            startClock()
        }
    }

    /// The person's Accept of the Mac's offer (Ask Before Receiving Files).
    func acceptIncoming() {
        queue.async { [self] in
            guard let i = inn, i.receiver.phase == .asking else { return }
            perform(i.receiver.accept(now: Self.clock()), i)
        }
    }

    /// The person's Decline: the Mac is told `declined`.
    func declineIncoming() {
        queue.async { [self] in
            guard let i = inn, i.receiver.phase == .asking else { return }
            perform(i.receiver.decline(.declined), i)
        }
    }

    /// The person's Cancel while files come, or while the Mac's panel is up for this device's pick.
    func cancelIncoming() {
        queue.async { [self] in
            if let i = inn { perform(i.receiver.stop(.cancelled, tellPeer: true), i); return }
            if pick != nil { endPick(FileReason.cancelled.rawValue, byPeer: false, tellPeer: true) }
        }
    }

    // MARK: From the network queue

    /// A kind 49 from the Mac on `connection`: the answer to this device's offer, its acknowledgements,
    /// its `done`, a cancel. Anything else (the Mac's own offers, which this build takes none of) is
    /// ignored.
    func received(_ t: FileTransfer, from connection: NWConnection) {
        queue.async { [self] in
            // From the Mac, for a transfer to this device: its offer, each file's end, a cancel (of that transfer,
            // or the Mac's answer to this device's pick).
            switch t.knownOp {
            case .offer?:
                incomingOffer(t, from: connection); return
            case .end?:
                if let i = inn, i.connection === connection, i.receiver.transfer == t.transfer {
                    perform(i.receiver.end(file: t.file, sha256: t.sha256, now: Self.clock()), i)
                }
                return
            case .cancel?:
                if let i = inn, i.connection === connection, i.receiver.transfer == t.transfer {
                    perform(i.receiver.peerCancelled(t.reason), i, message: t.message); return
                }
                if let p = pick, p.connection === connection, p.transfer == t.transfer {
                    endPick(t.reason ?? FileReason.nothingChosen.rawValue, byPeer: true, tellPeer: false, message: t.message); return
                }
            case .picking?:
                // The Mac's Open panel for this device's pick is up: in this picture, or on the Mac's own screen alone.
                if let p = pick, p.connection === connection, p.transfer == t.transfer {
                    onIncoming?(IncomingFiles(serial: p.serial, phase: .picking, names: [], total: 0, written: 0, since: p.at, asked: true,
                                              inPicture: t.inPicture == true))
                }
                return
            case .syncPlan?:
                syncPlanned(t, on: connection); return
            case .syncAsk?:
                if connection === syncConnection, context.syncs { syncRetryAt = Self.clock() }
                return
            default:
                break
            }
            guard let o = out, o.connection === connection, t.transfer == o.sender.transfer else { return }
            let now = Self.clock()
            switch t.knownOp {
            case .answer?:
                perform(o.sender.answered(t, now: now), o, message: t.message)
                if o.sender.phase == .sending || o.sender.phase == .finishing { phase(o, .sending, now: now) }
                pump(o)
            case .ack?:
                perform(o.sender.acked(file: t.file, offset: t.offset, now: now), o)
                guard out === o else { return }
                o.snapshot.acked = o.sender.ackedTotal
                if now - o.published >= Self.publishEvery { publish(o, now: now) }
                pump(o)
            case .done?:
                perform(o.sender.done(t), o)
            case .cancel?:
                perform(o.sender.peerCancelled(t.reason), o, message: t.message)
            case .offer?, .end?, .pick?, .picking?, .syncList?, .syncPlan?, .syncAsk?:
                break   // the Mac's own transfers and the Sill Folder's words, above; a pick or a listing never comes from the Mac
            case nil:
                break   // an op this build does not know
            }
        }
    }

    /// Kind 34 from the Mac on `connection`: a part of the file on its way to this device, written at once.
    func receivedPart(_ payload: Data, from connection: NWConnection) {
        queue.async { [self] in
            guard let i = inn, i.connection === connection, i.receiver.takesParts, let p = FileChunk.unpack(payload) else { return }
            perform(i.receiver.part(id: p.id, total: p.total, offset: p.offset, count: p.bytes.count, now: Self.clock()), i, bytes: p.bytes)
        }
    }

    /// SessionLink: the connection holds nothing any more after a file's message found no room.
    private func roomCame() {
        queue.async { [self] in if let o = out { pump(o) } }
    }

    // MARK: The transfer

    private func start(_ sources: [Source], on connection: NWConnection) {
        serials += 1
        let serial = serials
        let names = sources.map { FileNames.clean($0.name) }
        let snapshot = Snapshot(serial: serial, phase: .preparing, names: names, total: 0, acked: 0, since: Self.clock())
        // The person's files go first: a Sill Folder transfer to the Mac gives way (the Mac told `busy`; its round
        // ends), and the folder lists again once these are done (syncTick).
        if !sources.isEmpty { yieldSync(outgoing: true) }
        // One at a time: the rows and the share sheet's question offer nothing while one runs
        // (FilePolicy.deviceOffers says `busy`), so a second is only a race with its start; it is dropped,
        // and the running one's chip stays.
        guard preparing == nil, out == nil, !sources.isEmpty else {
            for s in sources where s.ownCopy { Self.deleteOwnCopy(s.url) }
            if !sources.isEmpty { onDropped?() }
            return
        }
        preparing = Preparing(serial: serial, connection: connection, sources: sources, snapshot: snapshot)
        onSnapshot?(snapshot)
        // The sizes, off this queue: a file in iCloud Drive downloads first, and a cancel meanwhile must
        // not wait for it.
        for s in sources where s.scoped {
            if s.url.startAccessingSecurityScopedResource() { accessing.append(s.url) }
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let sized = Self.sizes(sources)
            self?.queue.async { self?.prepared(serial, sized) }
        }
    }

    /// Each source's size, or the first that cannot be read (a folder among them).
    private enum Sized {
        case sizes([UInt64])
        case cantRead(name: String, folder: Bool)
    }

    private static func sizes(_ sources: [Source]) -> Sized {
        var out: [UInt64] = []
        for s in sources {
            if (try? s.url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                return .cantRead(name: FileNames.clean(s.name), folder: true)
            }
            guard let handle = try? openForReading(s.url), let size = try? handle.seekToEnd() else {
                return .cantRead(name: FileNames.clean(s.name), folder: false)
            }
            try? handle.close()
            out.append(size)
        }
        return .sizes(out)
    }

    /// `url` opened for reading under NSFileCoordinator (a file of a file provider, iCloud Drive among
    /// them, is downloaded first). The handle stays good after the coordination ends.
    private static func openForReading(_ url: URL) throws -> FileHandle {
        var coordination: NSError?
        var opened: Result<FileHandle, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordination) { u in
            opened = Result { try FileHandle(forReadingFrom: u) }
        }
        if let coordination { throw coordination }
        return try opened.get()
    }

    private func prepared(_ serial: Int, _ sized: Sized) {
        guard let p = preparing, p.serial == serial else { return }   // cancelled meanwhile
        preparing = nil
        let now = Self.clock()
        var snapshot = p.snapshot
        snapshot.since = now
        let sizes: [UInt64]
        switch sized {
        case .cantRead(let name, let folder):
            snapshot.phase = .stopped(reason: folder ? DeviceFilesCopy.folderReason : FileReason.cantRead.rawValue, message: nil,
                                      byPeer: false, name: name)
            cleanUp(p.sources)
            onSnapshot?(snapshot)
            return
        case .sizes(let s):
            sizes = s
        }
        let total = sizes.reduce(UInt64(0)) { $0 &+ $1 }
        snapshot.total = total
        // What the Mac would refuse anyway (FilePolicy.answer), said before anything goes.
        let tooMany = sizes.count > FilePolicy.maxFiles, tooBig = total > FilePolicy.maxBytes
        let ids = Self.ids(sizes.count)
        // Each name cleaned as the Mac will clean it (FileNames, idempotent): an offer of 500 long names stays
        // well under kind 49's cap.
        let files = zip(p.sources, zip(ids, sizes)).map { s, f in
            FileTransfer.File(id: f.0, name: FileNames.clean(s.name), size: f.1, type: s.type)
        }
        let transfer = UInt32.random(in: 1 ... .max)
        let offer = FileTransfer.offer(transfer: transfer, files: files)
        guard !tooMany, !tooBig, let payload = offer.payload else {
            snapshot.phase = .stopped(reason: (tooBig ? FileReason.tooBig : .tooMany).rawValue, message: nil, byPeer: false, name: nil)
            cleanUp(p.sources)
            onSnapshot?(snapshot)
            return
        }
        snapshot.phase = .offering
        let sender = FileSender(transfer: transfer, files: files.map { FileSender.Entry(id: $0.id, size: $0.size) }, now: now)
        let o = Outgoing(serial: serial, connection: p.connection, sources: p.sources, files: files, sender: sender, snapshot: snapshot)
        out = o
        o.held = Self.message(.fileTransfer, payload)
        publish(o, now: now)
        startClock()
        pump(o)
    }

    /// `n` file ids: random, never 0, none twice.
    private static func ids(_ n: Int) -> [UInt32] {
        var seen = Set<UInt32>(), out: [UInt32] = []
        while out.count < n {
            let id = UInt32.random(in: 1 ... .max)
            if seen.insert(id).inserted { out.append(id) }
        }
        return out
    }

    private static func message(_ kind: StreamMessageKind, _ payload: Data) -> Data {
        StreamMessage(kind: kind, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload).serialized()
    }

    /// The window now (FileFlow.window): the person's last input from SessionLink, the context's rest.
    private func window(now: Double) -> Int {
        if let w = windowOverride { return w }
        let active = FileFlow.active(lastInput: link.lastInputAt, now: now)
        return FileFlow.window(away: context.away, active: active, linkBehind: context.linkBehind)
    }

    /// Whatever may go now: what waited for room first, then the sender's next part or end while its
    /// window allows (FileSender.next), each read and hashed as it goes. Stops at the first that finds
    /// no room (SessionLink calls back, or the clock tries again).
    private func pump(_ o: Outgoing) {
        while out === o {
            if let data = o.held {
                switch link.sendFile(data, on: o.connection) {
                case .sent: o.held = nil
                case .later: return
                case .gone: perform(o.sender.stop(.lost, tellPeer: false), o); return
                }
            }
            guard let action = o.sender.next(window: window(now: Self.clock())) else { return }
            switch action {
            case .sendPart(let id, let offset, let count):
                guard let bytes = read(o, file: id, offset: offset, count: count) else {
                    let name = o.files.firstIndex { $0.id == id }.map { o.snapshot.names[$0] }
                    perform(o.sender.stop(.cantRead, tellPeer: true), o, name: name)
                    return
                }
                let size = o.files.first { $0.id == id }?.size ?? 0
                o.held = Self.message(.fileChunk, FileChunk.pack(id: id, name: "", total: size, offset: offset, bytes: bytes))
            case .sendEnd(let id):
                let digest = Base64URL.encode(Data(o.hash.finalize()))
                o.hash = SHA256()
                if let r = o.reading { try? r.handle.close() }
                o.reading = nil
                guard let payload = FileTransfer.end(transfer: o.sender.transfer, file: id, sha256: digest).payload else { return }
                o.held = Self.message(.fileTransfer, payload)
                if o.sender.phase == .finishing { phase(o, .finishing, now: Self.clock()) }
            case .send, .completed, .stopped:
                return   // only `next`'s two come here
            }
        }
    }

    /// `count` bytes of file `id` from `offset`, read in order (a file is opened at its first part and
    /// closed after its last), hashed; nil when they cannot be read whole (the file shrank, or went).
    private func read(_ o: Outgoing, file id: UInt32, offset: UInt64, count: Int) -> Data? {
        guard let index = o.files.firstIndex(where: { $0.id == id }) else { return nil }
        if o.reading?.index != index {
            if let r = o.reading { try? r.handle.close() }
            o.reading = nil
            let handle: FileHandle
            if o.sync {
                // A Sill Folder file: never through a link, on its way or at its end.
                let fd = syncDisk.open(url: o.sources[index].url)
                guard fd >= 0 else { return nil }
                handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            } else {
                guard let h = try? Self.openForReading(o.sources[index].url) else { return nil }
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

    /// The sender's actions but `next`'s: its kind 49s (a cancel, which goes on the person's lane so it
    /// never waits behind a part), its end.
    private func perform(_ actions: [FileSender.Action], _ o: Outgoing, message: String? = nil, name: String? = nil) {
        for a in actions {
            switch a {
            case .send(let t):
                if let payload = t.payload { link.send(Self.message(.fileTransfer, payload)) }
            case .sendPart, .sendEnd:
                break   // only from `next`, in `pump`
            case .completed(let t):
                o.snapshot.acked = o.sender.ackedTotal
                phase(o, .done(t), now: Self.clock())
                if o.sync {
                    let names = o.files.map(\.name)
                    say(SyncNotices.sent(names, copies: syncKeptTwice.copies))
                    syncKeptTwice.copies.subtract(names)
                }
                finish(o)
            case .stopped(let reason, let byPeer):
                phase(o, .stopped(reason: reason, message: message, byPeer: byPeer, name: name), now: Self.clock())
                if o.sync { say(SyncNotices.problems(reason, byMac: byPeer, o.files.map(\.name))) }
                finish(o)
            }
        }
    }

    private func phase(_ o: Outgoing, _ p: Snapshot.Phase, now: Double) {
        guard o.snapshot.phase != p else { return }
        o.snapshot.phase = p
        o.snapshot.since = now
        publish(o, now: now)
    }

    private func publish(_ o: Outgoing, now: Double) {
        o.published = now
        guard !o.sync else { return }       // the Sill Folder's files never show on the chip
        onSnapshot?(o.snapshot)
    }

    /// The transfer is over: its file closed, its scoped URLs let go, its own copies deleted.
    private func finish(_ o: Outgoing) {
        if let r = o.reading { try? r.handle.close() }
        o.reading = nil
        o.held = nil
        cleanUp(o.sources)
        if out === o { out = nil }
        stopClockIfIdle()
        if o.sync { syncTransferEnded() }
    }

    private func cleanUp(_ sources: [Source]) {
        for url in accessing { url.stopAccessingSecurityScopedResource() }
        accessing = []
        for s in sources where s.ownCopy { Self.deleteOwnCopy(s.url) }
    }

    /// A copy of Sill's own, and the folder of its own it sits in under the outbox.
    static func deleteOwnCopy(_ url: URL) {
        let fm = FileManager.default
        try? fm.removeItem(at: url)
        let folder = url.deletingLastPathComponent()
        if folder.deletingLastPathComponent().standardizedFileURL == outbox.standardizedFileURL { try? fm.removeItem(at: folder) }
    }

    /// Where copies of Sill's own wait to go (a photo's file, a shared file iOS copied in): tmp/SillOutbox,
    /// one folder for each pick, deleted once its transfer ends and, for what a quit left, at launch.
    static var outbox: URL { FileManager.default.temporaryDirectory.appendingPathComponent("SillOutbox", isDirectory: true) }

    /// At launch: what an earlier run left in the outbox.
    static func cleanOutbox() {
        try? FileManager.default.removeItem(at: outbox)
    }

    /// At launch: what an earlier run left half written of files from a Mac. A version of the Sill Folder's it was replacing
    /// as it ended is no such file: it goes to Removed from Sill Folder (SyncDisk.rescue).
    static func cleanIncoming(_ incoming: URL = SillDocuments.incoming, removed: URL = SillDocuments.syncRemoved) {
        SyncDisk.rescue(in: incoming) { try SyncDisk.moveAway($0, into: removed) }
        DeviceInbox(staging: incoming, folder: SillDocuments.fromMac).cleanLeftovers()
    }

    /// Files that came while the device was locked keep the app's ordinary protection, since iOS gives none a stricter one
    /// then: owed, and given at the next unlock or launch. Kept as a word alone, never a file's name.
    private static let protectKey = "Sill.protectLater"
    static func protectLater() { UserDefaults.standard.set(true, forKey: protectKey) }
    static func protectOwed() {
        guard UserDefaults.standard.bool(forKey: protectKey) else { return }
        DispatchQueue.global(qos: .utility).async {
            let fm = FileManager.default
            var all = true
            for folder in (try? fm.contentsOfDirectory(at: SillDocuments.documents, includingPropertiesForKeys: nil)) ?? []
            where folder.lastPathComponent.hasPrefix(DeviceFilesCopy.fromPrefix) {
                for file in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
                    do { try fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: file.path) } catch { all = false }
                }
            }
            if all { UserDefaults.standard.removeObject(forKey: protectKey) }
        }
    }

    // MARK: From the Mac

    /// The Mac's offer: refused (`busy`, `tooMany`, `tooBig`), asked about, or taken at once
    /// (FilePolicy.deviceAnswers, with this device's own judgement of whether it asked for them).
    private func incomingOffer(_ t: FileTransfer, from connection: NWConnection) {
        let now = Self.clock()
        guard let transfer = t.transfer else { return }
        guard let o = FilePolicy.offer(t) else {
            if let payload = FileTransfer.refused(transfer: transfer, reason: .damaged).payload { link.send(Self.message(.fileTransfer, payload)) }
            return
        }
        if t.sync == true { syncOffered(o, from: connection, now: now); return }
        let asked = FilePolicy.askedFor(o, pick: pick?.transfer, pickedAt: pick?.at, now: now) && pick?.connection === connection
        let answer = FilePolicy.deviceAnswers(o, receiving: inn != nil, askBefore: context.askBefore, askedFor: asked)
        if case .refuse(let why) = answer {
            if let payload = FileTransfer.refused(transfer: transfer, reason: why).payload { link.send(Self.message(.fileTransfer, payload)) }
            return
        }
        let serial: Int
        if asked, let p = pick { serial = p.serial; pick = nil } else { inSerials += 1; serial = inSerials }
        let receiver = FileReceiver(offer: o, place: DeviceFilesCopy.place(mac: context.mac), now: now)
        let folder = inbox.folder(context.mac)
        let snapshot = IncomingFiles(serial: serial, phase: .asking, names: receiver.files.map(\.name), total: o.total, written: 0,
                                     since: now, asked: asked, folder: folder)
        let i = Incoming(serial: serial, connection: connection, receiver: receiver, snapshot: snapshot, folder: folder)
        inn = i
        inbox.cleanLeftovers()
        startClock()
        if answer == .accept { perform(i.receiver.accept(now: now), i) } else { publish(i, now: now) }
    }

    /// The receiver's actions, in order. A write or a finish that fails skips the rest and stops the transfer
    /// with its reason (FileReceiver's contract).
    private func perform(_ actions: [FileReceiver.Action], _ i: Incoming, message: String? = nil, bytes: Data = Data()) {
        let now = Self.clock()
        for a in actions {
            switch a {
            case .send(let t):
                // On the person's lane: an ack never waits behind anything of a file.
                if let payload = t.payload { link.send(Self.message(.fileTransfer, payload)) }
                if t.knownOp == .answer, t.accept == true { phase(i, .receiving, now: now) }
            case .open(let file):
                do { i.part = try inbox.open(transfer: i.receiver.transfer, file: file) }
                catch { fail(i, error); return }
            case .write(_, _, let count):
                guard let part = i.part, count == bytes.count else { fail(i, DeviceInbox.Failure.cantSave); return }
                do { try inbox.write(bytes, to: part) } catch { fail(i, error); return }
                i.snapshot.written = i.receiver.bytesWritten
                if now - i.published >= Self.publishEvery { publish(i, now: now) }
            case .finish(let file, let sha):
                guard let part = i.part, let entry = i.receiver.files.first(where: { $0.id == file }) else {
                    fail(i, DeviceInbox.Failure.cantSave); return
                }
                i.part = nil
                let result: FileReceiver.Finish
                if let move = i.sync?[file] {
                    // A Sill Folder file: the bytes the plan named, placed only where the plan saw what it may replace.
                    do {
                        guard sha == move.sha256 else { inbox.discard(part); throw DeviceInbox.Failure.damaged }
                        let placed = try inbox.finishSync(part, size: entry.size, sha256: sha, name: move.target, base: move.base, disk: syncDisk,
                                                          away: syncAway)
                        result = .kept(move.target)
                        if placed {
                            if let came = SyncNotices.came(move, conflicts: syncKeptTwice.keys) { say([came]) }
                            syncKeptTwice.keys.remove(SyncPaths.key(move.target))
                        }
                    }
                    catch DeviceInbox.Failure.damaged { result = .damaged }
                    catch DeviceInbox.Failure.noRoom { result = .failed(.noRoom) }
                    catch { result = .failed(.cantSave) }
                } else {
                    do { result = .kept(try inbox.finish(part, size: entry.size, sha256: sha, name: entry.name, into: i.folder)) }
                    catch DeviceInbox.Failure.damaged { result = .damaged }
                    catch DeviceInbox.Failure.noRoom { result = .failed(.noRoom) }
                    catch { result = .failed(.cantSave) }
                }
                perform(i.receiver.finished(file, result, now: now), i)
                return
            case .deletePartials:
                if let part = i.part { inbox.discard(part) }
                i.part = nil
            case .completed(let names):
                i.snapshot.written = i.receiver.bytesWritten
                phase(i, .done(names), now: now)
                finishIncoming(i)
            case .stopped(let reason, let byPeer):
                let current = i.receiver.files.indices.contains(i.receiver.current) ? i.receiver.files[i.receiver.current] : nil
                phase(i, .stopped(reason: reason, message: message, byPeer: byPeer, name: current?.name), now: now)
                if let moves = i.sync { say(SyncNotices.problems(reason, byMac: byPeer, (current.flatMap { moves[$0.id]?.target }).map { [$0] } ?? [])) }
                finishIncoming(i)
            }
        }
    }

    private func fail(_ i: Incoming, _ error: Error) {
        let reason: FileReason = (error as? DeviceInbox.Failure) == .noRoom ? .noRoom : .cantSave
        perform(i.receiver.stop(reason, tellPeer: true), i)
    }

    private func phase(_ i: Incoming, _ p: IncomingFiles.Phase, now: Double) {
        guard i.snapshot.phase != p else { return }
        i.snapshot.phase = p
        i.snapshot.since = now
        publish(i, now: now)
    }

    private func publish(_ i: Incoming, now: Double) {
        i.published = now
        guard i.sync == nil else {
            // The Sill Folder's files never show as a person's transfer: its notices follow them, twice a second at most.
            guard var m = i.moving, now - i.movingSaid >= Self.movingEvery else { return }
            m.written = i.snapshot.written
            i.movingSaid = now
            onSyncMoving?(m)
            return
        }
        onIncoming?(i.snapshot)
    }

    private func finishIncoming(_ i: Incoming) {
        if let part = i.part { inbox.discard(part) }
        i.part = nil
        if inn === i { inn = nil }
        stopClockIfIdle()
        if i.sync != nil {
            onSyncMoving?(nil)
            syncTransferEnded()
        }
    }

    // MARK: The Sill Folder (docs/files-sync-plan.md §4)

    /// Both switches, the connection, the lock or the pairing changed: the folder is looked at every
    /// SyncPolicy.lookEvery seconds while it syncs, and listed at once. This device's own switch turned off stops the files
    /// on their way too, both ways, as the Mac's own does (docs/files-sync-plan.md, decision 7): with the round alone
    /// forgotten, they went on into and out of the folder, up to 2 GB each, the row saying off. (The Mac stops them itself
    /// at its switch, its lock and an unpairing, and the session's end is `stop`'s.)
    private func syncSwitched() {
        if context.syncs {
            if syncTimer == nil {
                let t = DispatchSource.makeTimerSource(queue: queue)
                t.schedule(deadline: .now(), repeating: SyncPolicy.lookEvery, leeway: .seconds(1))
                t.setEventHandler { [weak self] in self?.syncTick() }
                syncTimer = t
                t.resume()
            }
        } else {
            if !context.syncOn {
                if let o = out, o.sync { perform(o.sender.stop(.off, tellPeer: true), o) }
                if let i = inn, i.sync != nil { perform(i.receiver.stop(.off, tellPeer: true), i) }
            }
            syncTimer?.cancel(); syncTimer = nil
            syncConnection = nil; syncSentAt = nil; syncRetryAt = nil
            syncStatus.running = false
            onSync?(syncStatus)
        }
    }

    /// A Sill Folder transfer is busy either way.
    private var syncMoving: Bool { (out?.sync ?? false) || inn?.sync != nil }

    /// What the sync did, for its notices.
    private func say(_ events: [SyncNotices.Event]) {
        if !events.isEmpty { onSyncEvents?(events) }
    }

    /// A person's files go first: the Sill Folder's transfer to the Mac (`outgoing`) or from it stops, the Mac told
    /// `busy` (its round ends), and the folder lists again once the person's transfer is over (syncTick).
    private func yieldSync(outgoing: Bool) {
        if outgoing, let o = out, o.sync { perform(o.sender.stop(.busy, tellPeer: true), o) }
        if !outgoing, let i = inn, i.sync != nil { perform(i.receiver.stop(.busy, tellPeer: true), i) }
        syncRetryAt = Self.clock()
    }

    /// A listing when the session is new, the Mac asked, a refusal's wait is over, the folder changed or
    /// SyncPolicy.listEvery passed; never while one is in flight (15 s at most), its files move, the person's own
    /// files go to the Mac or their Get Files waits (theirs first).
    private func syncTick() {
        guard context.syncs, let c = link.connection else { return }
        let now = Self.clock()
        if syncConnection !== c { syncConnection = nil; syncSentAt = nil; syncRetryAt = now }
        if let sent = syncSentAt, now - sent > 15 { syncSentAt = nil; syncRetryAt = now }
        guard syncSentAt == nil, !syncMoving, out == nil, preparing == nil, pick == nil else { return }
        if let r = syncRetryAt, now >= r { syncList(on: c, now: now); return }
        if syncDisk.signature() != syncSignature || now - syncListedAt >= SyncPolicy.listEvery { syncList(on: c, now: now) }
    }

    private func syncList(on c: NWConnection, now: Double) {
        syncRetryAt = nil
        do { try syncDisk.prepare() } catch { syncStatus.unreadable = true; onSync?(syncStatus); return }
        let depth = context.syncDepth
        let listing = syncDisk.list(depth: depth)
        syncSignature = syncDisk.signature()
        syncListedAt = now
        // The folder itself cannot be read now: what it holds is not known, so no listing says it is gone.
        guard !listing.unknown else {
            syncStatus.unreadable = true; syncStatus.running = false
            syncRetryAt = now + 30
            onSync?(syncStatus)
            return
        }
        // A file too big, and a file or folder that cannot be read now, is held back by name (never listed as gone);
        // more items than a listing holds, no listing.
        guard listing.complete else {
            syncStatus.refusal = FileReason.tooMany.rawValue; syncStatus.running = false
            syncRetryAt = now + 30
            onSync?(syncStatus)
            say(SyncNotices.refused(FileReason.tooMany.rawValue))
            return
        }
        guard let token = syncDisk.token(),
              let payload = FileTransfer.syncList(folder: token, entries: listing.entries, skipped: listing.skipped, held: listing.held,
                                                  depth: depth).payload else {
            syncStatus.unreadable = true; syncStatus.running = false
            syncRetryAt = now + 30
            onSync?(syncStatus)
            return
        }
        syncLast = Dictionary(listing.entries.filter { !$0.isFolder }.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        syncListedDepth = depth
        link.send(Self.message(.fileTransfer, payload))
        syncConnection = c
        syncSentAt = now
        syncListed = (listing.skipped, listing.unreadable)
        syncStatus = SyncStatus(running: true, refusal: nil, skipped: listing.skipped, unreadable: false, unread: listing.unreadable)
        onSync?(syncStatus)
    }

    /// Where a file the sync removes or replaces goes: Removed from Sill Folder.
    private var syncAway: (URL) throws -> Void { { [syncRemoved] in try SyncDisk.moveAway($0, into: syncRemoved) } }

    /// The Mac's plan: its refusal (a wait, or its round's end for `busy`), or the device's steps, each only on a file
    /// still as it names, then the files it asked for as a sync offer.
    private func syncPlanned(_ t: FileTransfer, on connection: NWConnection) {
        guard connection === syncConnection else { return }
        syncSentAt = nil
        if t.steps == nil, let reason = t.reason {
            syncStatus.refusal = reason == FileReason.busy.rawValue ? nil : reason
            if reason != FileReason.busy.rawValue { syncStatus.running = false; syncRetryAt = Self.clock() + 30 }
            onSync?(syncStatus)
            say(SyncNotices.refused(reason))
            return
        }
        // Each step in order (folders made, renames, removals), only on paths as deep as this device listed, each only
        // if its item is still what the plan saw; then the files it asked for.
        var sends: [SyncStep] = [], done: [SyncStep] = []
        for s in t.steps ?? [] where SyncPaths.valid(s.name, depth: syncListedDepth) && (s.to.map { SyncPaths.valid($0, depth: syncListedDepth) } ?? true) {
            if s.knownOp == .send { sends.append(s) } else if syncDisk.apply(s, away: syncAway) { done.append(s) }
        }
        // What it did here, and what this device's own changes did on the Mac, for the notices.
        let events = SyncNotices.steps(done, sends: Set(sends.map(\.name))) + SyncNotices.macSteps(t.did ?? [], depth: syncListedDepth)
        for e in events {
            guard case .keptBoth(let copy) = e.what else { continue }
            syncKeptTwice.keys.insert(SyncPaths.key(e.path)); syncKeptTwice.copies.insert(copy)
        }
        say(events)
        syncStatus.refusal = nil
        syncStatus.skipped = syncListed.skipped + max(0, min(t.skipped ?? 0, SyncPolicy.maxEntries))
        syncStatus.unread = syncListed.unread + max(0, min(t.unreadable ?? 0, SyncPolicy.maxEntries))
        syncStatus.running = !(t.steps ?? []).isEmpty || syncMoving
        if !sends.isEmpty { syncSend(sends, on: connection) }
        onSync?(syncStatus)
        if !syncStatus.running { onSyncSettled?() }
    }

    /// The files the plan asked for, each still as the listing had it, as one sync offer (none while a transfer of
    /// this device's runs: the next round asks again).
    private func syncSend(_ steps: [SyncStep], on connection: NWConnection) {
        guard out == nil, preparing == nil else { return }
        var picked: [(SyncStep, UInt64)] = []
        for s in steps {
            guard let e = syncLast[s.name], e.sha256 == s.sha256, syncDisk.state(s.name) == .file(s.sha256) else { continue }
            picked.append((s, e.size))
        }
        guard !picked.isEmpty else { return }
        let ids = Self.ids(picked.count)
        let files = zip(ids, picked).map { FileTransfer.File(id: $0, name: $1.0.name, size: $1.1, sha256: $1.0.sha256) }
        let transfer = UInt32.random(in: 1 ... .max)
        guard let payload = FileTransfer.syncOffer(transfer: transfer, files: files).payload else { return }
        let now = Self.clock()
        serials += 1
        let sources = picked.map { Source(url: syncDisk.folder.appendingPathComponent($0.0.name, isDirectory: false), name: $0.0.name) }
        let snapshot = Snapshot(serial: serials, phase: .offering, names: files.map(\.name), total: files.reduce(0) { $0 &+ $1.size },
                                acked: 0, since: now)
        let o = Outgoing(serial: serials, connection: connection, sources: sources, files: files,
                         sender: FileSender(transfer: transfer, files: files.map { FileSender.Entry(id: $0.id, size: $0.size) }, now: now),
                         snapshot: snapshot)
        o.sync = true
        out = o
        o.held = Self.message(.fileTransfer, payload)
        startClock()
        pump(o)
    }

    /// The Mac's sync offer: taken at once while the switch is on and this device listed on that connection, every
    /// name one the folder takes (SyncPolicy.deviceTakes); refused `busy` while another transfer from the Mac runs.
    private func syncOffered(_ o: FilePolicy.Offer, from connection: NWConnection, now: Double) {
        let refuse = { [self] (why: FileReason) in
            if let payload = FileTransfer.refused(transfer: o.transfer, reason: why).payload { link.send(Self.message(.fileTransfer, payload)) }
        }
        guard inn == nil else { refuse(.busy); return }
        guard let moves = SyncPolicy.deviceTakes(o, on: context.syncOn, listed: syncConnection === connection, depth: syncListedDepth) else {
            refuse(.declined); return
        }
        inSerials += 1
        let receiver = FileReceiver(offer: o, place: SyncPolicy.folderName, now: now)
        let i = Incoming(serial: inSerials, connection: connection, receiver: receiver,
                         snapshot: IncomingFiles(serial: inSerials, phase: .asking, names: receiver.files.map(\.name), total: o.total, written: 0,
                                                 since: now, asked: false, folder: syncDisk.folder),
                         folder: syncDisk.folder)
        i.sync = moves
        i.moving = SyncNotices.Moving(transfer: inSerials, paths: o.files.compactMap { moves[$0.id]?.target },
                                      updates: moves.values.filter { $0.base != nil }.count, total: o.total)
        inn = i
        inbox.cleanLeftovers()
        startClock()
        syncStatus.running = true
        onSync?(syncStatus)
        perform(i.receiver.accept(now: now), i)
    }

    /// A Sill Folder transfer ended either way: the Mac asks for the next listing at its round's end.
    private func syncTransferEnded() {
        if !syncMoving { syncRetryAt = Self.clock() + SyncPolicy.lookEvery * 2 }     // in case its ask is lost
    }

    /// This device's pick ends without files: the Mac said why (`byPeer`), or this device stopped asking.
    private func endPick(_ reason: String, byPeer: Bool, tellPeer: Bool, message: String? = nil) {
        guard let p = pick else { return }
        pick = nil
        if tellPeer, let payload = FileTransfer.cancel(transfer: p.transfer, reason: .cancelled).payload {
            link.send(Self.message(.fileTransfer, payload))
        }
        onIncoming?(IncomingFiles(serial: p.serial, phase: .stopped(reason: reason, message: message, byPeer: byPeer, name: nil),
                                  names: [], total: 0, written: 0, since: Self.clock(), asked: true))
        stopClockIfIdle()
    }

    // MARK: The clock

    private func stopClockIfIdle() {
        guard out == nil, preparing == nil, inn == nil, pick == nil else { return }
        timer?.cancel()
        timer = nil
    }

    private func startClock() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + Self.tickEvery, repeating: Self.tickEvery, leeway: .milliseconds(50))
        t.setEventHandler { [weak self] in self?.tick() }
        timer = t
        t.resume()
    }

    /// No answer within a minute, no progress within 30 s (FileSender.tick); the transfer's connection
    /// no longer the session's (`lost`); what waited for a fence or a hold to end tried again.
    private func tick() {
        let now = Self.clock()
        if let i = inn {
            if link.connection !== i.connection { perform(i.receiver.stop(.lost, tellPeer: false), i) }
            else {
                perform(i.receiver.tick(now: now), i)
                if inn === i, i.snapshot.written != i.receiver.bytesWritten { i.snapshot.written = i.receiver.bytesWritten; publish(i, now: now) }
            }
        }
        if let p = pick {
            if link.connection !== p.connection { endPick(FileReason.lost.rawValue, byPeer: false, tellPeer: false) }
            else if now - p.at > FilePolicy.panelLimit + FilePolicy.pickSlack { endPick(FileReason.tookTooLong.rawValue, byPeer: false, tellPeer: true) }
        }
        guard let o = out else { stopClockIfIdle(); return }
        if link.connection !== o.connection {
            perform(o.sender.stop(.lost, tellPeer: false), o)
            return
        }
        perform(o.sender.tick(now: now), o)
        guard out === o else { return }
        if o.snapshot.acked != o.sender.ackedTotal { o.snapshot.acked = o.sender.ackedTotal; publish(o, now: now) }
        pump(o)
    }

    // MARK: For the checks

    /// The outgoing transfer's bytes sent and acknowledged, nil without one. Waits for the queue.
    var progress: (sent: UInt64, acked: UInt64, window: Int)? {
        queue.sync { out.map { ($0.sender.sentTotal, $0.sender.ackedTotal, window(now: Self.clock())) } }
    }

    /// Whether a transfer from the Mac runs or this device's pick waits. Waits for the queue.
    var receiving: Bool { queue.sync { inn != nil || pick != nil } }
}

/// Where files from the Mac are written (docs/files-plan.md §8.4): staged under Sill's own name in `staging`
/// (Library/Application Support/Sill/Incoming in the app: the same volume as Documents, never shown in the Files
/// app), created new and never through a link (0600), written with write(2), whose failure is an error and never an
/// exception (a full device ends the transfer `noRoom`), hashed as it goes; once whole and its size and SHA-256
/// are the Mac's, made 0644, protected (`complete`: unreadable while the device is locked, as the overview's §2.3
/// asks of From ‹Mac›) and moved into the Mac's folder (`folder(mac)`, Documents › From ‹Mac› in the app) under a
/// free name (FileNames.unique) with renamex_np(RENAME_EXCL), which never replaces anything. Foundation and
/// CryptoKit only: the device-files check runs it on a scratch folder. No stat-family call (lstat, stat, fstat):
/// those are file-timestamp APIs the privacy manifest does not declare (ITMS-91053, Scripts/release-ios.sh);
/// FileManager's attributes answer what kind of item is at a path, without following a link.
struct DeviceInbox {
    let staging: URL
    let folder: (String) -> URL

    enum Failure: Error, Equatable {
        /// The device is full (ENOSPC, EDQUOT).
        case noRoom
        case cantSave
        /// Its size or SHA-256 is not the Mac's.
        case damaged
    }

    /// One file on its way: its staging file, open for writing, and what has been written.
    final class Part {
        let url: URL
        fileprivate var fd: Int32
        fileprivate(set) var written: UInt64 = 0
        fileprivate var hash = SHA256()

        fileprivate init(url: URL, fd: Int32) { self.url = url; self.fd = fd }
        deinit { if fd >= 0 { close(fd) } }
    }

    /// What is at `path`, a link not followed: nil for nothing.
    private static func kind(_ path: String) -> FileAttributeType? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType
    }

    /// A folder made if it is missing, never a link.
    private static func folder(_ url: URL, protected: Bool) throws {
        if let kind = kind(url.path) {
            guard kind == .typeDirectory else { throw Failure.cantSave }
        } else {
            do { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) } catch { throw Failure.cantSave }
        }
        if protected { try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path) }
    }

    /// A new, empty staging file for `file` of `transfer`: created exclusively, never through a link, 0600.
    func open(transfer: UInt32, file: UInt32) throws -> Part {
        try Self.folder(staging, protected: false)
        let url = staging.appendingPathComponent(String(format: "%08x-%08x.part", transfer, file))
        let fd = Darwin.open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Self.failure(errno) }
        return Part(url: url, fd: fd)
    }

    /// The part's bytes at the end of what was written (parts come in order).
    func write(_ bytes: Data, to p: Part) throws {
        guard p.fd >= 0 else { throw Failure.cantSave }
        try bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            var done = 0
            while done < raw.count {
                let n = Darwin.write(p.fd, raw.baseAddress! + done, raw.count - done)
                if n < 0 {
                    if errno == EINTR { continue }
                    throw Self.failure(errno)
                }
                done += n
            }
        }
        p.hash.update(data: bytes)
        p.written += UInt64(bytes.count)
    }

    /// A Sill Folder file is whole (docs/files-sync-plan.md §4): its size and SHA-256 checked against the Mac's, then
    /// 0644 (the app's default protection, so a listing while the device is locked can still read it) and moved into
    /// the folder under `name` by `disk` only if what is there is what the plan saw (`base`), which goes out by `away`
    /// (SyncDisk.place). True: kept; false: what is there changed meanwhile, left for the next round. The staging file is
    /// deleted either way.
    func finishSync(_ p: Part, size: UInt64, sha256: String, name: String, base: String?, disk: SyncDisk,
                    away: @escaping (URL) throws -> Void) throws -> Bool {
        defer { discard(p) }
        try seal(p, size: size, sha256: sha256)
        return disk.place(p.url, as: name, base: base, sha256: sha256, away: away)
    }

    /// A whole file's first half of `finish` and `finishSync`: its size and SHA-256 checked against the Mac's, written
    /// out, made 0644 and closed.
    private func seal(_ p: Part, size: UInt64, sha256: String) throws {
        guard p.fd >= 0 else { throw Failure.cantSave }
        guard p.written == size, Base64URL.encode(Data(p.hash.finalize())) == sha256 else { throw Failure.damaged }
        guard fsync(p.fd) == 0 || errno == ENOTSUP else { throw Self.failure(errno) }
        guard fchmod(p.fd, 0o644) == 0 else { throw Self.failure(errno) }
        close(p.fd); p.fd = -1
    }

    /// The file is whole: its size and SHA-256 checked against the Mac's, then 0644, protected, and moved into
    /// `into` under a free name, which it returns. On any failure the staging file is deleted.
    func finish(_ p: Part, size: UInt64, sha256: String, name: String, into: URL) throws -> String {
        defer { discard(p) }
        try seal(p, size: size, sha256: sha256)
        try Self.folder(into, protected: true)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: p.url.path)
        let cleaned = FileNames.clean(name)
        var tried = Set<String>()
        for _ in 0..<64 {
            guard let candidate = FileNames.unique(cleaned, taken: { n in
                tried.contains(n.lowercased()) || Self.kind(into.appendingPathComponent(n).path) != nil
            }) else { break }
            if renamex_np(p.url.path, into.appendingPathComponent(candidate).path, UInt32(RENAME_EXCL)) == 0 { return candidate }
            guard errno == EEXIST else { throw Self.failure(errno) }
            tried.insert(candidate.lowercased())
        }
        throw Failure.cantSave
    }

    /// The staging file closed and deleted.
    func discard(_ p: Part) {
        if p.fd >= 0 { close(p.fd); p.fd = -1 }
        unlink(p.url.path)
    }

    /// Every staging file deleted (no transfer runs: one at a time, and this before each and at launch), but not what the Sill
    /// Folder set aside there (SyncDisk.rescue: in folders, which `unlink` leaves).
    func cleanLeftovers() {
        guard Self.kind(staging.path) == .typeDirectory else { return }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: staging.path)) ?? [] {
            unlink(staging.appendingPathComponent(name).path)
        }
    }

    private static func failure(_ code: Int32) -> Failure { code == ENOSPC || code == EDQUOT ? .noRoom : .cantSave }
}

extension SillDocuments {
    /// The Sill Folder (docs/files-sync-plan.md): Documents › Sill Folder, which Files shows as On My iPhone › Sill.
    static var syncFolder: URL { documents.appendingPathComponent(SyncPolicy.folderName, isDirectory: true) }
    /// Where a file removed by a sync goes: Documents › Removed from Sill Folder, beside it (no Trash for an app's own files).
    static var syncRemoved: URL { documents.appendingPathComponent(SyncPolicy.removedName, isDirectory: true) }

    /// Files from `mac`: Documents › From ‹Mac›. Here and not in SillDocuments.swift, which the recording check
    /// compiles with Foundation alone, since the folder's name is DeviceFilesCopy's (StreamProtocol's words).
    static func fromMac(_ mac: String) -> URL {
        documents.appendingPathComponent(DeviceFilesCopy.folderName(mac: mac), isDirectory: true)
    }
}
