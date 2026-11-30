import Foundation
import Network
import Security
import UniformTypeIdentifiers
import StreamProtocol

/// Localhost (`127.0.0.1`) + shared Keychain (`$(AppIdentifierPrefix)$(SILL_APP_BUNDLE_ID)`) handoff
/// between `SillShareExtension` and `Sill`. Uses a 2-phase user-space liveness handshake (`0xAA`) so a
/// suspended background app is detected in `0.45s` without buffering duplicate transfers, and per-chunk
/// progress watchdogs + `autoreleasepool` so multi-GB screen recordings stream with < 1 MB RAM.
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
        var token: String
        var items: [ItemMeta]

        init(token: String, items: [ItemMeta]) {
            self.token = token
            self.items = items
        }
    }

    struct EndpointInfo: Codable, Equatable, Sendable {
        var port: UInt16
        var token: String
        var updatedAt: Double

        init(port: UInt16, token: String, updatedAt: Double) {
            self.port = port
            self.token = token
            self.updatedAt = updatedAt
        }
    }

    enum AckStatus: UInt8, Sendable {
        case receivedVisible = 1
        case receivedBackground = 2
        case rejected = 0
    }

    static let headerAcceptedByte: UInt8 = 0xAA
    static let maxHeaderBytes = 262_144
    static let chunkSize = 65_536
    static let livenessTimeout: Double = 0.45
    static let chunkProgressTimeout: Double = 12.0

    static var hostBundleID: String {
        let id = Bundle.main.bundleIdentifier ?? "me.saffer.sill"
        if id.hasSuffix(".share") {
            return String(id.dropLast(".share".count))
        }
        return id
    }

    static var keychainService: String {
        "\(hostBundleID).handoff"
    }

    static let keychainAccount = "loopback-endpoint"

    static func openHostURL(wakeOnly: Bool = false) -> URL? {
        var comps = URLComponents()
        comps.scheme = hostBundleID
        comps.host = "share"
        if wakeOnly {
            comps.queryItems = [URLQueryItem(name: "wake", value: "1")]
        }
        return comps.url
    }

    static func isShareOpenURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == hostBundleID.lowercased() && url.host?.lowercased() == "share"
    }

    /// Appends `.ext` unless `base` already carries a declared file extension or the same extension
    /// (so dotted stems like `"Screenshot 2026-11-30 at 3.14.20 PM"` still receive `.png`).
    static func composeFilename(base: String, preferredExtension ext: String?) -> String {
        guard let ext, !ext.isEmpty else { return base }
        let existing = (base as NSString).pathExtension
        if !existing.isEmpty {
            if existing.caseInsensitiveCompare(ext) == .orderedSame { return base }
            if let ut = UTType(filenameExtension: existing), ut.isDeclared { return base }
        }
        return "\(base).\(ext)"
    }

    // MARK: - Shared Keychain Endpoint Discovery

    static func saveEndpoint(_ info: EndpointInfo) {
        guard let data = try? JSONEncoder().encode(info) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            add[kSecAttrSynchronizable as String] = kCFBooleanFalse
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    static func loadEndpoint() -> EndpointInfo? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(EndpointInfo.self, from: data)
    }

    static func randomToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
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

    private let queue = DispatchQueue(label: "sill.shared.inbox", qos: .userInitiated)
    private var listener: NWListener?
    private var token: String = SharedInbox.randomToken()
    private let outboxRoot: URL
    var isForegroundVisible: () -> Bool = { false }
    var onReceivedBatch: (([ReceivedFile]) -> Void)?

    init(outboxRoot: URL) {
        self.outboxRoot = outboxRoot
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
                        token: token,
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
        let freshToken = SharedInbox.randomToken()
        self.token = freshToken
        l.stateUpdateHandler = { [weak self, weak l] state in
            guard let self, let l, self.listener === l else { return }
            switch state {
            case .ready:
                if let port = l.port?.rawValue, port > 0 {
                    SharedInbox.saveEndpoint(SharedInbox.EndpointInfo(
                        port: port,
                        token: freshToken,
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
            self?.handleConnection(conn, expectedToken: freshToken)
        }
        listener = l
        l.start(queue: queue)
    }

    private func handleConnection(_ conn: NWConnection, expectedToken: String) {
        conn.start(queue: queue)
        receiveExact(from: conn, length: 4) { [weak self] lenData in
            guard let self, let lenData, lenData.count == 4 else {
                conn.cancel()
                return
            }
            let headerLen = lenData.withUnsafeBytes { ptr -> UInt32 in
                UInt32(bigEndian: ptr.loadUnaligned(as: UInt32.self))
            }
            guard headerLen > 0, Int(headerLen) <= SharedInbox.maxHeaderBytes else {
                Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
                return
            }
            self.receiveExact(from: conn, length: Int(headerLen)) { [weak self] headerData in
                guard let self,
                      let headerData,
                      let header = try? JSONDecoder().decode(SharedInbox.TransferHeader.self, from: headerData),
                      header.token == expectedToken,
                      !header.items.isEmpty,
                      header.items.count <= FilePolicy.maxFiles else {
                    Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
                    return
                }
                var total: UInt64 = 0
                for item in header.items {
                    let (sum, over) = total.addingReportingOverflow(item.size)
                    if over || sum > FilePolicy.maxBytes {
                        Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
                        return
                    }
                    total = sum
                }
                // Phase-1 user-space liveness proof (`0xAA`): tells the extension that `Sill` is actively
                // running in user space (not frozen in background) before any file bytes are streamed.
                conn.send(content: Data([SharedInbox.headerAcceptedByte]), completion: .contentProcessed { [weak self] err in
                    guard let self, err == nil else {
                        conn.cancel()
                        return
                    }
                    self.receiveFiles(items: header.items, from: conn)
                })
            }
        }
    }

    private func receiveFiles(items: [SharedInbox.ItemMeta], from conn: NWConnection) {
        let fm = FileManager.default
        let batchFolder = outboxRoot.appendingPathComponent("share-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: batchFolder, withIntermediateDirectories: true)
        } catch {
            Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
            return
        }

        var taken = Set<String>()
        var received: [ReceivedFile] = []

        func failBatch() {
            try? fm.removeItem(at: batchFolder)
            Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
        }

        func nextFile(index: Int) {
            if index >= items.count {
                DispatchQueue.main.async { [weak self] in
                    guard let self else {
                        try? FileManager.default.removeItem(at: batchFolder)
                        Self.sendByteAndClose(SharedInbox.AckStatus.rejected.rawValue, on: conn)
                        return
                    }
                    let visible = self.isForegroundVisible()
                    self.onReceivedBatch?(received)
                    self.queue.async {
                        Self.sendByteAndClose((visible ? SharedInbox.AckStatus.receivedVisible : .receivedBackground).rawValue,
                                              on: conn)
                    }
                }
                return
            }
            let meta = items[index]
            let wanted = FileNames.clean(meta.name)
            let name = FileNames.unique(wanted) { taken.contains($0.lowercased()) } ?? UUID().uuidString
            taken.insert(name.lowercased())
            let fileURL = batchFolder.appendingPathComponent(name)
            guard fm.createFile(atPath: fileURL.path, contents: nil),
                  let handle = try? FileHandle(forWritingTo: fileURL) else {
                failBatch()
                return
            }
            streamBytes(remaining: meta.size, into: handle, from: conn) { ok in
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
                             done: @escaping (Bool) -> Void) {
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
                self.streamBytes(remaining: left, into: handle, from: conn, done: done)
            }
        }
    }

    private func receiveExact(from conn: NWConnection, length: Int, buffer: Data = Data(),
                              done: @escaping (Data?) -> Void) {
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
            var next = buffer
            next.append(chunk)
            if next.count >= length {
                done(next)
            } else if isComplete {
                done(nil)
            } else {
                self.receiveExact(from: conn, length: length, buffer: next, done: done)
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

    /// Streams `files` to `endpoint` on `127.0.0.1`, returning a thread-safe cancellation closure.
    /// Phase 1 requires `0xAA` user-space liveness proof within `0.45s` (instantly catching a suspended
    /// host app before sending any file bytes); Phase 2 streams 64 KiB chunks with a `12s` per-chunk watchdog.
    @discardableResult
    static func sendBatch(_ files: [StagedFile], to endpoint: SharedInbox.EndpointInfo,
                          queue: DispatchQueue,
                          done: @escaping @Sendable (SharedInbox.AckStatus?) -> Void) -> (@Sendable () -> Void) {
        guard let nwPort = NWEndpoint.Port(rawValue: endpoint.port) else {
            done(nil)
            return {}
        }
        let header = SharedInbox.TransferHeader(
            token: endpoint.token,
            items: files.map { SharedInbox.ItemMeta(name: $0.name, size: $0.size, type: $0.type) }
        )
        guard let headerBytes = try? JSONEncoder().encode(header),
              headerBytes.count <= SharedInbox.maxHeaderBytes else {
            done(nil)
            return {}
        }
        var prefix = Data(capacity: 4 + headerBytes.count)
        var lenBE = UInt32(headerBytes.count).bigEndian
        withUnsafeBytes(of: &lenBE) { prefix.append(contentsOf: $0) }
        prefix.append(headerBytes)

        let conn = NWConnection(host: .ipv4(.loopback), port: nwPort, using: .tcp)
        final class RunState: @unchecked Sendable {
            let lock = NSLock()
            var finished = false
            var timer: DispatchWorkItem?
            var currentHandle: FileHandle?
        }
        let state = RunState()

        let finish: @Sendable (SharedInbox.AckStatus?) -> Void = { status in
            state.lock.lock()
            let first = !state.finished
            state.finished = true
            let timer = state.timer
            state.timer = nil
            let fh = state.currentHandle
            state.currentHandle = nil
            state.lock.unlock()
            guard first else { return }
            timer?.cancel()
            try? fh?.close()
            conn.cancel()
            done(status)
        }

        let armWatchdog: @Sendable (Double) -> Void = { seconds in
            let work = DispatchWorkItem { finish(nil) }
            state.lock.lock()
            let old = state.timer
            if state.finished {
                state.lock.unlock()
                return
            }
            state.timer = work
            state.lock.unlock()
            old?.cancel()
            queue.asyncAfter(deadline: .now() + seconds, execute: work)
        }

        armWatchdog(SharedInbox.livenessTimeout)

        conn.stateUpdateHandler = { connState in
            switch connState {
            case .ready:
                conn.send(content: prefix, completion: .contentProcessed { err in
                    if err != nil { finish(nil); return }
                    conn.receive(minimumIncompleteLength: 1, maximumLength: 1) { livenessData, _, _, livenessErr in
                        guard livenessErr == nil,
                              livenessData?.first == SharedInbox.headerAcceptedByte else {
                            finish(nil)
                            return
                        }
                        armWatchdog(SharedInbox.chunkProgressTimeout)
                        sendFilesSequentially(files, index: 0, on: conn, state: state, armWatchdog: armWatchdog) { ok in
                            guard ok else { finish(nil); return }
                            armWatchdog(SharedInbox.chunkProgressTimeout)
                            conn.receive(minimumIncompleteLength: 1, maximumLength: 1) { ackData, _, _, ackErr in
                                guard ackErr == nil, let byte = ackData?.first,
                                      let ack = SharedInbox.AckStatus(rawValue: byte) else {
                                    finish(nil)
                                    return
                                }
                                finish(ack)
                            }
                        }
                    }
                })
            case .failed, .cancelled:
                finish(nil)
            default:
                break
            }
        }
        conn.start(queue: queue)
        return { finish(nil) }
    }

    private static func sendFilesSequentially<StateType: AnyObject>(
        _ files: [StagedFile], index: Int, on conn: NWConnection, state: StateType,
        armWatchdog: @escaping @Sendable (Double) -> Void,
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
        sendChunks(handle: handle, remaining: file.size, on: conn, armWatchdog: armWatchdog) { ok in
            try? handle.close()
            guard ok else { done(false); return }
            sendFilesSequentially(files, index: index + 1, on: conn, state: state, armWatchdog: armWatchdog, done: done)
        }
    }

    private static func sendChunks(handle: FileHandle, remaining: UInt64, on conn: NWConnection,
                                   armWatchdog: @escaping @Sendable (Double) -> Void,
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
        armWatchdog(SharedInbox.chunkProgressTimeout)
        conn.send(content: data, completion: .contentProcessed { err in
            if err != nil { done(false); return }
            sendChunks(handle: handle, remaining: left, on: conn, armWatchdog: armWatchdog, done: done)
        })
    }
}
