import CryptoKit
import Foundation
import Network
import Security
import UniformTypeIdentifiers
import StreamProtocol

/// Localhost (`127.0.0.1`) + dedicated Keychain group (`$(AppIdentifierPrefix)$(SILL_APP_BUNDLE_ID).handoff`)
/// handoff between `SillShareExtension` and `Sill`.
///
/// Security & resource design:
/// - Dedicated `.handoff` Keychain access group keeps the main app's default Keychain group (which holds
///   Sill's Ed25519 pairing private key) completely inaccessible to the Share Extension.
/// - Mutual HMAC-SHA256 challenge-response over a random 16-byte client nonce authenticates BOTH ends
///   before any filenames or file bytes cross loopback, so a stale port reused after Sill exits learns
///   neither the token nor any shared metadata.
/// - A single `DispatchSourceTimer` per connection enforces liveness (`0.45 s`) and per-chunk progress
///   (`12 s` client / `15 s` server) with `O(1)` memory regardless of recording size.
enum SharedInbox {
    struct ItemMeta: Codable, Equatable, Sendable {
        var name: String
        var size: UInt64
        var type: String?

        init(name: String, size: UInt64, type: String? = nil) {
            self.name = name
            self.size = size
            self.type = type
        }
    }

    struct TransferHeader: Codable, Equatable, Sendable {
        var batchID: String
        var items: [ItemMeta]

        init(batchID: String, items: [ItemMeta]) {
            self.batchID = batchID
            self.items = items
        }
    }

    struct EndpointInfo: Codable, Equatable, Sendable {
        var port: UInt16
        var secretHex: String
        var updatedAt: Double

        init(port: UInt16, secretHex: String, updatedAt: Double) {
            self.port = port
            self.secretHex = secretHex
            self.updatedAt = updatedAt
        }
    }

    enum AckStatus: UInt8, Sendable {
        case received = 1
        case rejected = 0
    }

    static let livenessByte: UInt8 = 0xAA
    static let nonceLength = 16
    static let macLength = 32
    static let clientHelloLength = nonceLength + macLength      // 48 bytes
    static let serverHelloLength = 1 + macLength                // 33 bytes
    static let maxHeaderBytes = 262_144
    static let chunkSize = 65_536
    static let livenessTimeout: Double = 0.45
    static let clientProgressTimeout: Double = 12.0
    static let serverProgressTimeout: Double = 15.0

    static var hostBundleID: String {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "SILLHostBundleIdentifier") as? String,
           !configured.isEmpty, !configured.contains("$(") {
            return configured
        }
        let id = Bundle.main.bundleIdentifier ?? "me.saffer.sill"
        if id.hasSuffix(".share") {
            return String(id.dropLast(".share".count))
        }
        return id
    }

    static var handoffAccessGroup: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "SILLHandoffKeychainGroup") as? String,
              !raw.isEmpty, !raw.contains("$(") else {
            return nil
        }
        return raw
    }

    static var keychainService: String {
        "\(hostBundleID).handoff"
    }

    static let keychainAccount = "loopback-endpoint-v2"

    /// Appends `.ext` unless `base` already carries a declared file extension or the same extension
    /// (so dotted stems like `"Screenshot 2026-11-30 at 3.14.20 PM"` still receive `.png`).
    static func composeFilename(base: String, preferredExtension ext: String?) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = trimmed.isEmpty ? "Shared" : trimmed
        guard let ext = ext?.trimmingCharacters(in: CharacterSet(charactersIn: ".")), !ext.isEmpty else {
            return stem
        }
        let existing = (stem as NSString).pathExtension
        if !existing.isEmpty {
            if existing.caseInsensitiveCompare(ext) == .orderedSame { return stem }
            if let ut = UTType(filenameExtension: existing), ut.isDeclared { return stem }
        }
        return "\(stem).\(ext)"
    }

    // MARK: - Mutual HMAC-SHA256 Handshake

    static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }

    static func randomSecretHex() -> String {
        randomBytes(32).map { String(format: "%02x", $0) }.joined()
    }

    static func decodeHex(_ hex: String) -> Data? {
        guard hex.count == 64 else { return nil }
        var out = Data(capacity: 32)
        var idx = hex.startIndex
        for _ in 0..<32 {
            let next = hex.index(idx, offsetBy: 2)
            guard let byte = UInt8(hex[idx..<next], radix: 16) else { return nil }
            out.append(byte)
            idx = next
        }
        return out
    }

    static func hmac(secret: Data, role: String, nonce: Data) -> Data {
        var msg = Data(role.utf8)
        msg.append(nonce)
        let code = HMAC<SHA256>.authenticationCode(for: msg, using: SymmetricKey(data: secret))
        return Data(code)
    }

    static func verifyHMAC(secret: Data, role: String, nonce: Data, tag: Data) -> Bool {
        var msg = Data(role.utf8)
        msg.append(nonce)
        return HMAC<SHA256>.isValidAuthenticationCode(tag, authenticating: msg, using: SymmetricKey(data: secret))
    }

    // MARK: - Shared Keychain Endpoint Discovery

    private static func baseKeychainQuery(withGroup: Bool) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        if withGroup, let group = handoffAccessGroup {
            q[kSecAttrAccessGroup as String] = group
        }
        return q
    }

    static func saveEndpoint(_ info: EndpointInfo) {
        guard let data = try? JSONEncoder().encode(info) else { return }
        func write(withGroup: Bool) -> OSStatus {
            let query = baseKeychainQuery(withGroup: withGroup)
            let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
            if status == errSecItemNotFound {
                var add = query
                add[kSecValueData as String] = data
                add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                add[kSecAttrSynchronizable as String] = kCFBooleanFalse
                return SecItemAdd(add as CFDictionary, nil)
            }
            return status
        }
        let st = write(withGroup: true)
        #if targetEnvironment(simulator)
        if st == errSecMissingEntitlement {
            _ = write(withGroup: false)
        }
        #else
        _ = st
        #endif
    }

    static func loadEndpoint() -> EndpointInfo? {
        func read(withGroup: Bool) -> (OSStatus, Data?) {
            var query = baseKeychainQuery(withGroup: withGroup)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            let st = SecItemCopyMatching(query as CFDictionary, &result)
            return (st, result as? Data)
        }
        var (st, data) = read(withGroup: true)
        #if targetEnvironment(simulator)
        if st == errSecMissingEntitlement {
            (st, data) = read(withGroup: false)
        }
        #endif
        guard st == errSecSuccess, let data else { return nil }
        return try? JSONDecoder().decode(EndpointInfo.self, from: data)
    }
}

// MARK: - Single-Timer Idle Watchdog (`O(1)` memory)

final class ConnectionIdleWatchdog: @unchecked Sendable {
    private let lock = NSLock()
    private var deadlineUptime: Double
    private var cancelled = false
    private let timer: DispatchSourceTimer

    init(timeout: Double, queue: DispatchQueue, onTimeout: @escaping @Sendable () -> Void) {
        self.deadlineUptime = ProcessInfo.processInfo.systemUptime + timeout
        self.timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + min(0.15, timeout), repeating: min(0.25, max(0.05, timeout / 2)))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let expired: Bool = self.lock.withLock {
                guard !self.cancelled else { return false }
                if ProcessInfo.processInfo.systemUptime >= self.deadlineUptime {
                    self.cancelled = true
                    return true
                }
                return false
            }
            if expired {
                self.timer.cancel()
                onTimeout()
            }
        }
        timer.resume()
    }

    func bump(timeout: Double) {
        lock.withLock {
            guard !cancelled else { return }
            deadlineUptime = ProcessInfo.processInfo.systemUptime + timeout
        }
    }

    func stop() {
        let shouldCancel = lock.withLock { () -> Bool in
            guard !cancelled else { return false }
            cancelled = true
            return true
        }
        if shouldCancel {
            timer.cancel()
        }
    }
}

// MARK: - Process-Wide Host Loopback Receiver (`127.0.0.1` only)

final class SharedInboxServer: @unchecked Sendable {
    static let shared = SharedInboxServer(
        outboxRoot: FileManager.default.temporaryDirectory.appendingPathComponent("SillOutbox", isDirectory: true)
    )

    struct ReceivedFile: Sendable {
        let url: URL
        let name: String
        let type: String?
    }

    struct TargetCandidate {
        let object: AnyObject
        let isSceneVisible: () -> Bool
        let takesImmediately: () -> Bool
        let lastUsedUptime: () -> Double
        let deliver: ([ReceivedFile]) -> Bool
    }

    private struct WeakTarget {
        weak var object: AnyObject?
        let isSceneVisible: () -> Bool
        let takesImmediately: () -> Bool
        let lastUsedUptime: () -> Double
        let deliver: ([ReceivedFile]) -> Bool
    }

    private let queue = DispatchQueue(label: "sill.shared.inbox", qos: .userInitiated)
    private var listener: NWListener?
    private var secretHex: String = SharedInbox.randomSecretHex()
    private let outboxRoot: URL
    private var completedBatches: [(id: String, ack: UInt8)] = []

    /// Accessed on main thread only.
    private var targets: [WeakTarget] = []

    init(outboxRoot: URL) {
        self.outboxRoot = outboxRoot
    }

    /// Registers a `StreamClient` window session (main thread). Multiple iPad windows register independently;
    /// delivery picks the visible active session that accepts files (most recently used first).
    func registerTarget(_ candidate: TargetCandidate) {
        assert(Thread.isMainThread)
        targets.removeAll { $0.object == nil || $0.object === candidate.object }
        targets.append(WeakTarget(
            object: candidate.object,
            isSceneVisible: candidate.isSceneVisible,
            takesImmediately: candidate.takesImmediately,
            lastUsedUptime: candidate.lastUsedUptime,
            deliver: candidate.deliver
        ))
    }

    private func deliverOnMain(_ files: [ReceivedFile]) -> Bool {
        assert(Thread.isMainThread)
        targets.removeAll { $0.object == nil }
        guard !targets.isEmpty else { return false }
        let ranked = targets.sorted { a, b in
            let aVis = a.isSceneVisible(), bVis = b.isSceneVisible()
            if aVis != bVis { return aVis && !bVis }
            let aTakes = a.takesImmediately(), bTakes = b.takesImmediately()
            if aTakes != bTakes { return aTakes && !bTakes }
            return a.lastUsedUptime() > b.lastUsedUptime()
        }
        for target in ranked where target.object != nil {
            if target.deliver(files) { return true }
        }
        return false
    }

    func ensureListening() {
        queue.async { [weak self] in
            self?.startIfNeeded()
        }
    }

    private func startIfNeeded() {
        if let l = listener {
            switch l.state {
            case .ready:
                if let port = l.port?.rawValue, port > 0 {
                    SharedInbox.saveEndpoint(SharedInbox.EndpointInfo(
                        port: port,
                        secretHex: secretHex,
                        updatedAt: Date().timeIntervalSince1970
                    ))
                }
                return
            case .setup, .waiting:
                return
            default:
                l.cancel()
                listener = nil
            }
        }
        let params = NWParameters.tcp
        params.acceptLocalOnly = true
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        guard let l = try? NWListener(using: params) else { return }
        let freshSecret = SharedInbox.randomSecretHex()
        self.secretHex = freshSecret
        l.stateUpdateHandler = { [weak self, weak l] state in
            guard let self, let l, self.listener === l else { return }
            switch state {
            case .ready:
                if let port = l.port?.rawValue, port > 0 {
                    SharedInbox.saveEndpoint(SharedInbox.EndpointInfo(
                        port: port,
                        secretHex: freshSecret,
                        updatedAt: Date().timeIntervalSince1970
                    ))
                }
            case .failed, .cancelled:
                if self.listener === l { self.listener = nil }
            default:
                break
            }
        }
        l.newConnectionHandler = { [weak self] conn in
            self?.handleConnection(conn, expectedSecretHex: freshSecret)
        }
        listener = l
        l.start(queue: queue)
    }

    private func recordBatch(_ id: String, ack: UInt8) {
        completedBatches.removeAll { $0.id == id }
        completedBatches.append((id, ack))
        if completedBatches.count > 32 {
            completedBatches.removeFirst(completedBatches.count - 32)
        }
    }

    private func cachedBatchAck(_ id: String) -> UInt8? {
        completedBatches.first(where: { $0.id == id })?.ack
    }

    private func handleConnection(_ conn: NWConnection, expectedSecretHex: String) {
        guard let secret = SharedInbox.decodeHex(expectedSecretHex) else {
            conn.cancel()
            return
        }
        let cleanupLock = NSLock()
        var activeFolder: URL?
        var activeHandle: FileHandle?

        let abortConnection: @Sendable () -> Void = {
            let (handle, folder) = cleanupLock.withLock { () -> (FileHandle?, URL?) in
                let h = activeHandle; activeHandle = nil
                let f = activeFolder; activeFolder = nil
                return (h, f)
            }
            try? handle?.close()
            if let folder { try? FileManager.default.removeItem(at: folder) }
            conn.cancel()
        }

        let watchdog = ConnectionIdleWatchdog(timeout: SharedInbox.serverProgressTimeout, queue: queue) {
            abortConnection()
        }

        conn.start(queue: queue)

        // Phase 1: Mutual HMAC-SHA256 handshake (48-byte ClientHello -> 33-byte ServerHello).
        receiveExact(from: conn, length: SharedInbox.clientHelloLength, watchdog: watchdog) { [weak self] hello in
            guard let self, let hello, hello.count == SharedInbox.clientHelloLength else {
                watchdog.stop()
                abortConnection()
                return
            }
            let nonce = Data(hello.prefix(SharedInbox.nonceLength))
            let clientTag = Data(hello.suffix(SharedInbox.macLength))
            guard SharedInbox.verifyHMAC(secret: secret, role: "sill-share-client-v2", nonce: nonce, tag: clientTag) else {
                watchdog.stop()
                abortConnection()
                return
            }
            var serverReply = Data([SharedInbox.livenessByte])
            serverReply.append(SharedInbox.hmac(secret: secret, role: "sill-share-server-v2", nonce: nonce))
            watchdog.bump(timeout: SharedInbox.serverProgressTimeout)
            conn.send(content: serverReply, completion: .contentProcessed { [weak self] err in
                guard let self, err == nil else {
                    watchdog.stop()
                    abortConnection()
                    return
                }
                // Phase 2: Authenticated TransferHeader + file stream.
                self.receiveExact(from: conn, length: 4, watchdog: watchdog) { [weak self] lenData in
                    guard let self, let lenData, lenData.count == 4 else {
                        watchdog.stop()
                        abortConnection()
                        return
                    }
                    let headerLen = lenData.withUnsafeBytes { ptr -> UInt32 in
                        UInt32(bigEndian: ptr.loadUnaligned(as: UInt32.self))
                    }
                    guard headerLen > 0, Int(headerLen) <= SharedInbox.maxHeaderBytes else {
                        watchdog.stop()
                        Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
                        return
                    }
                    self.receiveExact(from: conn, length: Int(headerLen), watchdog: watchdog) { [weak self] headerData in
                        guard let self,
                              let headerData,
                              let header = try? JSONDecoder().decode(SharedInbox.TransferHeader.self, from: headerData),
                              !header.batchID.isEmpty,
                              !header.items.isEmpty,
                              header.items.count <= FilePolicy.maxFiles else {
                            watchdog.stop()
                            Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
                            return
                        }
                        if let cached = self.cachedBatchAck(header.batchID) {
                            watchdog.stop()
                            Self.sendByteAndClose(cached, on: conn)
                            return
                        }
                        var total: UInt64 = 0
                        for item in header.items {
                            let (sum, over) = total.addingReportingOverflow(item.size)
                            if over || sum > FilePolicy.maxBytes {
                                watchdog.stop()
                                Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
                                return
                            }
                            total = sum
                        }
                        self.receiveFiles(batchID: header.batchID, items: header.items, from: conn,
                                          watchdog: watchdog, cleanupLock: cleanupLock,
                                          setFolder: { activeFolder = $0 },
                                          setHandle: { activeHandle = $0 })
                    }
                }
            })
        }
    }

    private func receiveFiles(
        batchID: String,
        items: [SharedInbox.ItemMeta],
        from conn: NWConnection,
        watchdog: ConnectionIdleWatchdog,
        cleanupLock: NSLock,
        setFolder: @escaping (URL?) -> Void,
        setHandle: @escaping (FileHandle?) -> Void
    ) {
        let fm = FileManager.default
        let batchFolder = outboxRoot.appendingPathComponent("share-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: batchFolder, withIntermediateDirectories: true)
        } catch {
            watchdog.stop()
            Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
            return
        }
        cleanupLock.withLock { setFolder(batchFolder) }

        var taken = Set<String>()
        var received: [ReceivedFile] = []

        func failBatch() {
            watchdog.stop()
            cleanupLock.withLock {
                setHandle(nil)
                setFolder(nil)
            }
            try? fm.removeItem(at: batchFolder)
            Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
        }

        func nextFile(index: Int) {
            if index >= items.count {
                watchdog.stop()
                cleanupLock.withLock {
                    setHandle(nil)
                    setFolder(nil)
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self else {
                        try? FileManager.default.removeItem(at: batchFolder)
                        Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
                        return
                    }
                    if let cached = self.queue.sync(execute: { self.cachedBatchAck(batchID) }) {
                        try? FileManager.default.removeItem(at: batchFolder)
                        Self.sendByteAndClose(cached, on: conn)
                        return
                    }
                    let accepted = self.deliverOnMain(received)
                    if !accepted {
                        try? FileManager.default.removeItem(at: batchFolder)
                    }
                    let byte = (accepted ? SharedInbox.AckStatus.received : .rejected).rawValue
                    self.queue.async {
                        if accepted {
                            self.recordBatch(batchID, ack: byte)
                        }
                        Self.sendByteAndClose(byte, on: conn)
                    }
                }
                return
            }
            let meta = items[index]
            let wanted = FileNames.clean(meta.name)
            let name = FileNames.unique(wanted) { taken.contains($0.lowercased()) } ?? UUID().uuidString
            taken.insert(name.lowercased())
            let fileURL = batchFolder.appendingPathComponent(name)
            let fd = open(fileURL.path, O_CREAT | O_EXCL | O_NOFOLLOW | O_WRONLY, 0o600)
            guard fd >= 0 else {
                failBatch()
                return
            }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            cleanupLock.withLock { setHandle(handle) }
            streamBytes(remaining: meta.size, into: handle, from: conn, watchdog: watchdog) { ok in
                cleanupLock.withLock { setHandle(nil) }
                try? handle.close()
                guard ok else {
                    failBatch()
                    return
                }
                received.append(ReceivedFile(url: fileURL, name: name, type: meta.type))
                nextFile(index: index + 1)
            }
        }

        nextFile(index: 0)
    }

    private func streamBytes(remaining: UInt64, into handle: FileHandle, from conn: NWConnection,
                             watchdog: ConnectionIdleWatchdog, done: @escaping (Bool) -> Void) {
        guard remaining > 0 else {
            done(true)
            return
        }
        let ask = Int(min(remaining, UInt64(SharedInbox.chunkSize)))
        conn.receive(minimumIncompleteLength: 1, maximumLength: ask) { [weak self] data, _, isComplete, error in
            guard let self, error == nil, let data, !data.isEmpty else {
                done(false)
                return
            }
            watchdog.bump(timeout: SharedInbox.serverProgressTimeout)
            var writeOK = false
            autoreleasepool {
                writeOK = (try? handle.write(contentsOf: data)) != nil
            }
            guard writeOK else {
                done(false)
                return
            }
            let left = remaining - UInt64(data.count)
            if left == 0 {
                done(true)
            } else if isComplete {
                done(false)
            } else {
                self.streamBytes(remaining: left, into: handle, from: conn, watchdog: watchdog, done: done)
            }
        }
    }

    private func receiveExact(from conn: NWConnection, length: Int, buffer: Data = Data(),
                              watchdog: ConnectionIdleWatchdog, done: @escaping (Data?) -> Void) {
        let needed = length - buffer.count
        guard needed > 0 else {
            done(buffer)
            return
        }
        conn.receive(minimumIncompleteLength: 1, maximumLength: needed) { [weak self] chunk, _, isComplete, error in
            guard let self, error == nil, let chunk, !chunk.isEmpty else {
                done(nil)
                return
            }
            watchdog.bump(timeout: SharedInbox.serverProgressTimeout)
            var next = buffer
            next.append(chunk)
            if next.count >= length {
                done(next)
            } else if isComplete {
                done(nil)
            } else {
                self.receiveExact(from: conn, length: length, buffer: next, watchdog: watchdog, done: done)
            }
        }
    }

    private static func sendByteAndClose(_ byte: UInt8, on conn: NWConnection) {
        conn.send(content: Data([byte]), completion: .contentProcessed { _ in
            conn.cancel()
        })
    }
}

// MARK: - Extension Loopback Sender

enum SharedInboxClient {
    struct StagedFile: Sendable {
        let url: URL
        let name: String
        let size: UInt64
        let type: String?
    }

    enum SendOutcome: Equatable, Sendable {
        case received
        case rejected
        case unreachable
    }

    /// Streams `files` to `endpoint` on `127.0.0.1` using mutual HMAC-SHA256 authentication before sending
    /// any filenames or file bytes, and a single `DispatchSourceTimer` (`O(1)` memory) for liveness/chunk timeouts.
    @discardableResult
    static func sendBatch(_ files: [StagedFile], batchID: String, to endpoint: SharedInbox.EndpointInfo,
                          queue: DispatchQueue,
                          done: @escaping @Sendable (SendOutcome) -> Void) -> (@Sendable () -> Void) {
        guard let nwPort = NWEndpoint.Port(rawValue: endpoint.port),
              let secret = SharedInbox.decodeHex(endpoint.secretHex) else {
            done(.unreachable)
            return {}
        }
        let header = SharedInbox.TransferHeader(
            batchID: batchID,
            items: files.map { SharedInbox.ItemMeta(name: $0.name, size: $0.size, type: $0.type) }
        )
        guard let headerBytes = try? JSONEncoder().encode(header),
              headerBytes.count <= SharedInbox.maxHeaderBytes else {
            done(.rejected)
            return {}
        }
        var headerFrame = Data(capacity: 4 + headerBytes.count)
        var lenBE = UInt32(headerBytes.count).bigEndian
        withUnsafeBytes(of: &lenBE) { headerFrame.append(contentsOf: $0) }
        headerFrame.append(headerBytes)

        let nonce = SharedInbox.randomBytes(SharedInbox.nonceLength)
        var clientHello = Data(capacity: SharedInbox.clientHelloLength)
        clientHello.append(nonce)
        clientHello.append(SharedInbox.hmac(secret: secret, role: "sill-share-client-v2", nonce: nonce))

        let conn = NWConnection(host: .ipv4(.loopback), port: nwPort, using: .tcp)
        let stateLock = NSLock()
        var finished = false

        var watchdogRef: ConnectionIdleWatchdog?
        let finish: @Sendable (SendOutcome) -> Void = { outcome in
            let shouldRun = stateLock.withLock { () -> Bool in
                guard !finished else { return false }
                finished = true
                return true
            }
            guard shouldRun else { return }
            watchdogRef?.stop()
            conn.cancel()
            done(outcome)
        }

        let watchdog = ConnectionIdleWatchdog(timeout: SharedInbox.livenessTimeout, queue: queue) {
            finish(.unreachable)
        }
        watchdogRef = watchdog

        conn.stateUpdateHandler = { connState in
            switch connState {
            case .ready:
                conn.send(content: clientHello, completion: .contentProcessed { err in
                    if err != nil { finish(.unreachable); return }
                    receiveExactClient(from: conn, length: SharedInbox.serverHelloLength) { serverHello in
                        guard let serverHello,
                              serverHello.count == SharedInbox.serverHelloLength,
                              serverHello.first == SharedInbox.livenessByte else {
                            finish(.unreachable)
                            return
                        }
                        let serverTag = Data(serverHello.dropFirst())
                        guard SharedInbox.verifyHMAC(secret: secret, role: "sill-share-server-v2", nonce: nonce, tag: serverTag) else {
                            finish(.unreachable)
                            return
                        }
                        // Authenticated live Sill receiver confirmed in user space!
                        watchdog.bump(timeout: SharedInbox.clientProgressTimeout)
                        conn.send(content: headerFrame, completion: .contentProcessed { hdrErr in
                            if hdrErr != nil { finish(.unreachable); return }
                            watchdog.bump(timeout: SharedInbox.clientProgressTimeout)
                            sendFilesSequentially(files, index: 0, on: conn, watchdog: watchdog) { ok in
                                guard ok else { finish(.unreachable); return }
                                watchdog.bump(timeout: SharedInbox.clientProgressTimeout)
                                conn.receive(minimumIncompleteLength: 1, maximumLength: 1) { ackData, _, _, ackErr in
                                    guard ackErr == nil, let byte = ackData?.first,
                                          let ack = SharedInbox.AckStatus(rawValue: byte) else {
                                        finish(.unreachable)
                                        return
                                    }
                                    finish(ack == .received ? .received : .rejected)
                                }
                            }
                        })
                    }
                })
            case .failed, .cancelled:
                finish(.unreachable)
            default:
                break
            }
        }
        conn.start(queue: queue)
        return { finish(.unreachable) }
    }

    private static func receiveExactClient(from conn: NWConnection, length: Int, buffer: Data = Data(),
                                           done: @escaping @Sendable (Data?) -> Void) {
        let needed = length - buffer.count
        guard needed > 0 else {
            done(buffer)
            return
        }
        conn.receive(minimumIncompleteLength: 1, maximumLength: needed) { chunk, _, isComplete, error in
            guard error == nil, let chunk, !chunk.isEmpty else {
                done(nil)
                return
            }
            var next = buffer
            next.append(chunk)
            if next.count >= length {
                done(next)
            } else if isComplete {
                done(nil)
            } else {
                receiveExactClient(from: conn, length: length, buffer: next, done: done)
            }
        }
    }

    private static func sendFilesSequentially(
        _ files: [StagedFile], index: Int, on conn: NWConnection,
        watchdog: ConnectionIdleWatchdog,
        done: @escaping @Sendable (Bool) -> Void
    ) {
        if index >= files.count {
            done(true)
            return
        }
        let file = files[index]
        guard let handle = try? FileHandle(forReadingFrom: file.url) else {
            done(false)
            return
        }
        sendChunks(handle: handle, remaining: file.size, on: conn, watchdog: watchdog) { ok in
            try? handle.close()
            guard ok else { done(false); return }
            sendFilesSequentially(files, index: index + 1, on: conn, watchdog: watchdog, done: done)
        }
    }

    private static func sendChunks(handle: FileHandle, remaining: UInt64, on conn: NWConnection,
                                   watchdog: ConnectionIdleWatchdog,
                                   done: @escaping @Sendable (Bool) -> Void) {
        guard remaining > 0 else {
            done(true)
            return
        }
        let ask = Int(min(remaining, UInt64(SharedInbox.chunkSize)))
        var chunk: Data?
        autoreleasepool {
            chunk = try? handle.read(upToCount: ask)
        }
        guard let data = chunk, !data.isEmpty else {
            done(false)
            return
        }
        let left = remaining - UInt64(data.count)
        watchdog.bump(timeout: SharedInbox.clientProgressTimeout)
        conn.send(content: data, completion: .contentProcessed { err in
            if err != nil { done(false); return }
            sendChunks(handle: handle, remaining: left, on: conn, watchdog: watchdog, done: done)
        })
    }
}
