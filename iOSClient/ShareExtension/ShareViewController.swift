import CoreImage
import ImageIO
import UIKit
import UniformTypeIdentifiers
import StreamProtocol

@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private final class CancelController: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false
        private var cancelSocket: (@Sendable () -> Void)?
        private var waiters: [DispatchSemaphore] = []

        var isCancelled: Bool {
            lock.withLock { cancelled }
        }

        func setSocketCancel(_ fn: (@Sendable () -> Void)?) {
            let runNow = lock.withLock { () -> (@Sendable () -> Void)? in
                if cancelled { return fn }
                cancelSocket = fn
                return nil
            }
            runNow?()
        }

        func registerWaiter(_ sem: DispatchSemaphore) -> Bool {
            lock.withLock {
                if cancelled { return false }
                waiters.append(sem)
                return true
            }
        }

        func unregisterWaiter(_ sem: DispatchSemaphore) {
            lock.withLock {
                waiters.removeAll { $0 === sem }
            }
        }

        func cancel() {
            let (sock, sems) = lock.withLock { () -> ((@Sendable () -> Void)?, [DispatchSemaphore]) in
                guard !cancelled else { return (nil, []) }
                cancelled = true
                let s = cancelSocket
                cancelSocket = nil
                let w = waiters
                waiters = []
                return (s, w)
            }
            sock?()
            for s in sems { s.signal() }
        }
    }

    private final class OutcomeBox: @unchecked Sendable {
        private let lock = NSLock()
        private var value: SharedInboxClient.SendOutcome = .unreachable
        func set(_ v: SharedInboxClient.SendOutcome) {
            lock.withLock { value = v }
        }
        func get() -> SharedInboxClient.SendOutcome {
            lock.withLock { value }
        }
    }

    private final class NameLedger: @unchecked Sendable {
        private let lock = NSLock()
        private var taken = Set<String>()

        func reserve(base: String, ext: String?) -> String {
            let raw = SharedInbox.composeFilename(base: base, preferredExtension: ext)
            let wanted = FileNames.clean(raw)
            return lock.withLock {
                let unique = FileNames.unique(wanted) { taken.contains($0.lowercased()) } ?? UUID().uuidString
                taken.insert(unique.lowercased())
                return unique
            }
        }
    }

    private static let fallbackSerializeQueue = DispatchQueue(label: "sill.share.fallback", qos: .userInitiated)
    private static let maxInMemoryDataBytes = 32 * 1024 * 1024
    private static let staleStagingAgeSeconds: Int64 = 600

    private let statusLabel = UILabel()
    private let detailLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let cancelButton = UIButton(type: .system)

    private let handoffQueue = DispatchQueue(label: "sill.share.handoff", qos: .userInitiated)
    private let cancelState = CancelController()
    private let stagingLock = NSLock()
    private var stagingDir: URL?
    private let batchID = UUID().uuidString
    private var started = false

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        beginShareFlow()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.black.withAlphaComponent(0.28)

        let card = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
        card.translatesAutoresizingMaskIntoConstraints = false
        card.layer.cornerRadius = 22
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        view.addSubview(card)

        spinner.color = .white
        spinner.startAnimating()
        spinner.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.text = "Sending to Sill…"
        statusLabel.font = .preferredFont(forTextStyle: .headline)
        statusLabel.textColor = .white
        statusLabel.textAlignment = .center

        detailLabel.text = "Preparing original files…"
        detailLabel.font = .preferredFont(forTextStyle: .footnote)
        detailLabel.textColor = UIColor.white.withAlphaComponent(0.7)
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 3

        var config = UIButton.Configuration.filled()
        config.title = "Cancel"
        config.cornerStyle = .capsule
        config.baseBackgroundColor = UIColor.white.withAlphaComponent(0.14)
        config.baseForegroundColor = .white
        config.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 20, bottom: 7, trailing: 20)
        cancelButton.configuration = config
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [spinner, statusLabel, detailLabel, cancelButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.setCustomSpacing(14, after: detailLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(greaterThanOrEqualToConstant: 250),
            card.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.84),

            stack.topAnchor.constraint(equalTo: card.contentView.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.contentView.bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor, constant: -22),
        ])
    }

    @objc private func cancelTapped() {
        cancelState.cancel()
        cleanupStaging()
        extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }

    private func cleanupStaging() {
        let dir = stagingLock.withLock { () -> URL? in
            let d = stagingDir
            stagingDir = nil
            return d
        }
        if let dir {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// Sweeps leftover `SillShare-<epoch>-<uuid>` directories older than 10 minutes by parsing `<epoch>`
    /// directly from the directory name (avoiding filesystem creation-timestamp APIs that require a
    /// `FileTimestamp` privacy manifest declaration).
    private static func sweepStaleStagingFolders() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        guard let entries = try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil,
                                                        options: [.skipsHiddenFiles]) else { return }
        let nowEpoch = Int64(Date().timeIntervalSince1970)
        for entry in entries {
            let name = entry.lastPathComponent
            guard name.hasPrefix("SillShare-") else { continue }
            let parts = name.split(separator: "-", maxSplits: 2)
            if parts.count == 3, let created = Int64(parts[1]) {
                if nowEpoch - created > staleStagingAgeSeconds {
                    try? fm.removeItem(at: entry)
                }
            }
        }
    }

    private func showErrorUI(message: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.cleanupStaging()
            self.spinner.stopAnimating()
            self.statusLabel.text = "Couldn’t Share to Sill"
            self.detailLabel.text = message
            var cfg = self.cancelButton.configuration
            cfg?.title = "Close"
            self.cancelButton.configuration = cfg
        }
    }

    private func fail(message: String) {
        guard !cancelState.isCancelled else { return }
        showErrorUI(message: message)
    }

    private func beginShareFlow() {
        Self.sweepStaleStagingFolders()
        let extensionItems = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let providers = extensionItems.flatMap { $0.attachments ?? [] }
        guard !providers.isEmpty else {
            fail(message: "Nothing to share was found.")
            return
        }
        guard providers.count <= FilePolicy.maxFiles else {
            fail(message: "That’s more than \(FilePolicy.maxFiles) files. Share fewer at a time.")
            return
        }

        let fm = FileManager.default
        let epoch = Int64(Date().timeIntervalSince1970)
        let dir = fm.temporaryDirectory.appendingPathComponent("SillShare-\(epoch)-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            fail(message: "Couldn’t prepare temporary storage.")
            return
        }
        stagingLock.withLock { stagingDir = dir }
        detailLabel.text = providers.count == 1 ? "Preparing 1 item…" : "Preparing \(providers.count) items…"

        stageAllProviders(providers, into: dir) { [weak self] result in
            guard let self, !self.cancelState.isCancelled else { return }
            switch result {
            case .failure(let err):
                self.fail(message: err.message)
            case .success(let staged):
                self.detailLabel.text = "Handing off to Sill…"
                self.handoffToHostApp(staged)
            }
        }
    }

    private struct StageError: Error {
        let message: String
    }

    private func stageAllProviders(_ providers: [NSItemProvider], into dir: URL,
                                   done: @escaping (Result<[SharedInboxClient.StagedFile], StageError>) -> Void) {
        let lock = NSLock()
        var slots = [SharedInboxClient.StagedFile?](repeating: nil, count: providers.count)
        let names = NameLedger()
        var firstError: String?
        var nextIndex = 0
        var active = 0
        var finishedAll = false
        let maxConcurrent = 4
        let cancelState = self.cancelState

        func launchMore() {
            while true {
                lock.lock()
                if finishedAll || cancelState.isCancelled {
                    lock.unlock()
                    return
                }
                if firstError != nil || nextIndex >= providers.count {
                    if active == 0 && !finishedAll {
                        finishedAll = true
                        let err = firstError
                        let collected = slots.compactMap { $0 }
                        lock.unlock()
                        DispatchQueue.main.async {
                            if let err {
                                done(.failure(StageError(message: err)))
                            } else if collected.isEmpty {
                                done(.failure(StageError(message: "Sill couldn’t read the shared item.")))
                            } else {
                                done(.success(collected))
                            }
                        }
                    } else {
                        lock.unlock()
                    }
                    return
                }
                if active >= maxConcurrent {
                    lock.unlock()
                    return
                }
                let idx = nextIndex
                nextIndex += 1
                active += 1
                lock.unlock()

                Self.stageOne(provider: providers[idx], index: idx, into: dir, names: names) { res in
                    lock.lock()
                    active -= 1
                    switch res {
                    case .success(let file):
                        slots[idx] = file
                    case .failure(let err):
                        if firstError == nil { firstError = err.message }
                    }
                    let shouldRefill = !finishedAll && active < maxConcurrent
                    lock.unlock()
                    if shouldRefill { launchMore() }
                }
            }
        }

        launchMore()
    }

    private func attemptSend(_ staged: [SharedInboxClient.StagedFile], to endpoint: SharedInbox.EndpointInfo) -> SharedInboxClient.SendOutcome {
        let sem = DispatchSemaphore(value: 0)
        guard cancelState.registerWaiter(sem) else { return .unreachable }
        defer { cancelState.unregisterWaiter(sem) }
        let box = OutcomeBox()
        let cancelConn = SharedInboxClient.sendBatch(staged, batchID: batchID, to: endpoint, queue: handoffQueue) { outcome in
            box.set(outcome)
            sem.signal()
        }
        cancelState.setSocketCancel(cancelConn)
        sem.wait()
        cancelState.setSocketCancel(nil)
        return cancelState.isCancelled ? .unreachable : box.get()
    }

    private func handoffToHostApp(_ staged: [SharedInboxClient.StagedFile]) {
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Sill share handoff") { [weak self] expired in
            guard let self else { return }
            if expired {
                self.cancelState.cancel()
                self.showErrorUI(message: "iOS paused the share before it finished. Try sharing while Sill is open.")
                return
            }
            guard !self.cancelState.isCancelled else { return }

            guard let endpoint = SharedInbox.loadEndpoint() else {
                self.fail(message: "Open Sill first (or keep Sill in Split View or Picture in Picture), then share again.")
                return
            }

            switch self.attemptSend(staged, to: endpoint) {
            case .received:
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.cleanupStaging()
                    self.extensionContext?.completeRequest(returningItems: nil)
                }
            case .rejected:
                self.fail(message: "Sill couldn’t take these files right now.")
            case .unreachable:
                self.fail(message: "Open Sill first (or keep Sill in Split View or Picture in Picture), then share again.")
            }
        }
    }

    private static func preferredType(for provider: NSItemProvider) -> String? {
        let ids = provider.registeredTypeIdentifiers.filter { id in
            guard let ut = UTType(id) else { return false }
            if ut.conforms(to: .livePhoto) || ut.conforms(to: .directory) || ut.conforms(to: .folder) || ut.conforms(to: .package) {
                return false
            }
            if ut.conforms(to: .url) && !ut.conforms(to: .fileURL) {
                return false
            }
            return true
        }
        if let media = ids.first(where: { id in
            guard let ut = UTType(id) else { return false }
            return ut.conforms(to: .movie) || ut.conforms(to: .image) || ut.conforms(to: .pdf) || ut.conforms(to: .audio)
        }) {
            return media
        }
        if let data = ids.first(where: { id in
            guard let ut = UTType(id) else { return false }
            return ut.conforms(to: .data) && !ut.conforms(to: .url)
        }) {
            return data
        }
        return ids.first(where: { id in
            guard let ut = UTType(id) else { return false }
            return ut.conforms(to: .fileURL) || (ut.conforms(to: .item) && !ut.conforms(to: .url))
        })
    }

    private static func isDirectoryOrPackage(_ url: URL) -> Bool {
        let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return vals?.isDirectory == true || vals?.isPackage == true
    }

    private static func fileSize(at url: URL) -> UInt64? {
        guard !isDirectoryOrPackage(url),
              let handle = try? FileHandle(forReadingFrom: url),
              let size = try? handle.seekToEnd() else { return nil }
        try? handle.close()
        return size
    }

    private static func writeImageDirectToPNG(_ image: UIImage, to dest: URL) -> UInt64? {
        var ok = false
        autoreleasepool {
            let cgImage: CGImage?
            if let direct = image.cgImage {
                cgImage = direct
            } else if let ci = image.ciImage {
                cgImage = CIContext(options: nil).createCGImage(ci, from: ci.extent)
            } else {
                cgImage = nil
            }
            guard let cgImage,
                  let imgDest = CGImageDestinationCreateWithURL(dest as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                return
            }
            let orientation = cgImagePropertyOrientation(from: image.imageOrientation)
            let props: [CFString: Any] = [kCGImagePropertyOrientation: orientation]
            CGImageDestinationAddImage(imgDest, cgImage, props as CFDictionary)
            ok = CGImageDestinationFinalize(imgDest)
        }
        return ok ? fileSize(at: dest) : nil
    }

    private static func cgImagePropertyOrientation(from ui: UIImage.Orientation) -> UInt32 {
        switch ui {
        case .up: return 1
        case .down: return 3
        case .left: return 8
        case .right: return 6
        case .upMirrored: return 2
        case .downMirrored: return 4
        case .leftMirrored: return 5
        case .rightMirrored: return 7
        @unknown default: return 1
        }
    }

    private static func stageOne(provider: NSItemProvider, index: Int, into dir: URL,
                                 names: NameLedger,
                                 done: @escaping (Result<SharedInboxClient.StagedFile, StageError>) -> Void) {
        let fallbackBase = "Shared \(index + 1)"
        let suggested = provider.suggestedName.flatMap { $0.isEmpty ? nil : $0 }
        guard let typeID = preferredType(for: provider) else {
            done(.failure(StageError(message: "Folders and web links aren’t sent as files.")))
            return
        }
        let preferredExt = UTType(typeID)?.preferredFilenameExtension

        _ = provider.loadFileRepresentation(forTypeIdentifier: typeID) { url, _ in
            let fm = FileManager.default
            if let url {
                if isDirectoryOrPackage(url) {
                    done(.failure(StageError(message: "Sill sends files, not folders.")))
                    return
                }
                let urlStem = url.deletingPathExtension().lastPathComponent
                let base = suggested ?? (urlStem.isEmpty ? fallbackBase : urlStem)
                let ext = preferredExt ?? (url.pathExtension.isEmpty ? nil : url.pathExtension)
                let name = names.reserve(base: base, ext: ext)
                let dest = dir.appendingPathComponent(name)
                if (try? fm.copyItem(at: url, to: dest)) != nil, let size = fileSize(at: dest) {
                    done(.success(SharedInboxClient.StagedFile(url: dest, name: name, size: size, type: typeID)))
                    return
                }
                try? fm.removeItem(at: dest)
            }
            if UTType(typeID)?.conforms(to: .movie) == true {
                done(.failure(StageError(message: "Couldn’t read video “\(suggested ?? fallbackBase)”.")))
                return
            }
            fallbackSerializeQueue.async {
                stageFallbackItem(provider: provider, typeID: typeID, suggested: suggested, fallbackBase: fallbackBase,
                                  preferredExt: preferredExt, into: dir, names: names, done: done)
            }
        }
    }

    private static func stageFallbackItem(provider: NSItemProvider, typeID: String, suggested: String?,
                                          fallbackBase: String, preferredExt: String?, into dir: URL,
                                          names: NameLedger,
                                          done: @escaping (Result<SharedInboxClient.StagedFile, StageError>) -> Void) {
        provider.loadItem(forTypeIdentifier: typeID, options: nil) { item, _ in
            let fm = FileManager.default
            if let url = item as? URL, url.isFileURL {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if isDirectoryOrPackage(url) {
                    done(.failure(StageError(message: "Sill sends files, not folders.")))
                    return
                }
                let stem = url.deletingPathExtension().lastPathComponent
                let base = suggested ?? (stem.isEmpty ? fallbackBase : stem)
                let ext = url.pathExtension.isEmpty ? preferredExt : url.pathExtension
                let name = names.reserve(base: base, ext: ext)
                let dest = dir.appendingPathComponent(name)
                if (try? fm.copyItem(at: url, to: dest)) != nil, let size = fileSize(at: dest) {
                    done(.success(SharedInboxClient.StagedFile(url: dest, name: name, size: size, type: typeID)))
                } else {
                    done(.failure(StageError(message: "Couldn’t copy “\(base)”.")))
                }
                return
            }
            if let image = item as? UIImage {
                let base = suggested ?? "Screenshot"
                let name = names.reserve(base: base, ext: "png")
                let dest = dir.appendingPathComponent(name)
                if let size = writeImageDirectToPNG(image, to: dest) {
                    done(.success(SharedInboxClient.StagedFile(url: dest, name: name, size: size, type: UTType.png.identifier)))
                } else {
                    done(.failure(StageError(message: "Couldn’t save screenshot.")))
                }
                return
            }
            if let data = item as? Data {
                guard data.count <= maxInMemoryDataBytes else {
                    done(.failure(StageError(message: "That item is too large for an in-memory share.")))
                    return
                }
                let base = suggested ?? fallbackBase
                let name = names.reserve(base: base, ext: preferredExt)
                let dest = dir.appendingPathComponent(name)
                if (try? data.write(to: dest, options: .atomic)) != nil {
                    done(.success(SharedInboxClient.StagedFile(url: dest, name: name, size: UInt64(data.count), type: typeID)))
                } else {
                    done(.failure(StageError(message: "Couldn’t write shared data.")))
                }
                return
            }
            done(.failure(StageError(message: "Sill couldn’t load “\(suggested ?? fallbackBase)”.")))
        }
    }
}
