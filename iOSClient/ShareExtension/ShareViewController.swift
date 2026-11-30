import UIKit
import ImageIO
import UniformTypeIdentifiers
import ObjectiveC.runtime
import StreamProtocol

@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private final class CancelController: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false
        private var cancelSocket: (@Sendable () -> Void)?
        private var waiters: [DispatchSemaphore] = []

        var isCancelled: Bool {
            lock.lock()
            defer { lock.unlock() }
            return cancelled
        }

        func setSocketCancel(_ fn: (@Sendable () -> Void)?) {
            lock.lock()
            if cancelled {
                lock.unlock()
                fn?()
                return
            }
            cancelSocket = fn
            lock.unlock()
        }

        func registerWaiter(_ sem: DispatchSemaphore) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if cancelled { return false }
            waiters.append(sem)
            return true
        }

        func unregisterWaiter(_ sem: DispatchSemaphore) {
            lock.lock()
            waiters.removeAll { $0 === sem }
            lock.unlock()
        }

        func cancel() {
            lock.lock()
            guard !cancelled else {
                lock.unlock()
                return
            }
            cancelled = true
            let sock = cancelSocket
            cancelSocket = nil
            let sems = waiters
            waiters = []
            lock.unlock()
            sock?()
            for s in sems { s.signal() }
        }
    }

    private final class AckBox: @unchecked Sendable {
        private let lock = NSLock()
        private var value: SharedInbox.AckStatus?
        func set(_ v: SharedInbox.AckStatus?) {
            lock.lock(); value = v; lock.unlock()
        }
        func get() -> SharedInbox.AckStatus? {
            lock.lock(); defer { lock.unlock() }; return value
        }
    }

    private final class NameLedger: @unchecked Sendable {
        private let lock = NSLock()
        private var taken = Set<String>()

        func reserve(base: String, ext: String?) -> String {
            let raw = SharedInbox.composeFilename(base: base, preferredExtension: ext)
            let wanted = FileNames.clean(raw)
            lock.lock()
            defer { lock.unlock() }
            let unique = FileNames.unique(wanted) { taken.contains($0.lowercased()) } ?? UUID().uuidString
            taken.insert(unique.lowercased())
            return unique
        }
    }

    private static let fallbackSerializeQueue = DispatchQueue(label: "sill.share.fallback", qos: .userInitiated)

    private let statusLabel = UILabel()
    private let detailLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let cancelButton = UIButton(type: .system)

    private let handoffQueue = DispatchQueue(label: "sill.share.handoff", qos: .userInitiated)
    private let cancelState = CancelController()
    private let stagingLock = NSLock()
    private var stagingDir: URL?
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
        detailLabel.numberOfLines = 2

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
        stagingLock.lock()
        let dir = stagingDir
        stagingDir = nil
        stagingLock.unlock()
        if let dir {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    private static func sweepStaleStagingFolders() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        guard let entries = try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: [.creationDateKey],
                                                        options: [.skipsHiddenFiles]) else { return }
        let now = Date().timeIntervalSince1970
        for entry in entries where entry.lastPathComponent.hasPrefix("SillShare-") {
            if let created = (try? entry.resourceValues(forKeys: [.creationDateKey]))?.creationDate,
               now - created.timeIntervalSince1970 > 600 {
                try? fm.removeItem(at: entry)
            }
        }
    }

    private func fail(message: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.cancelState.isCancelled else { return }
            self.cleanupStaging()
            self.spinner.stopAnimating()
            self.statusLabel.text = "Couldn’t Share to Sill"
            self.detailLabel.text = message
            var cfg = self.cancelButton.configuration
            cfg?.title = "Close"
            self.cancelButton.configuration = cfg
        }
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
        let dir = fm.temporaryDirectory.appendingPathComponent("SillShare-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            fail(message: "Couldn’t prepare temporary storage.")
            return
        }
        stagingLock.lock()
        stagingDir = dir
        stagingLock.unlock()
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
                    let allIdle = (active == 0)
                    if allIdle && !finishedAll {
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
                    let canContinue = active < maxConcurrent
                    lock.unlock()
                    if canContinue { launchMore() }
                }

                lock.lock()
                let full = active >= maxConcurrent
                lock.unlock()
                if full { return }
            }
        }

        launchMore()
    }

    private func attemptSend(_ staged: [SharedInboxClient.StagedFile], to endpoint: SharedInbox.EndpointInfo) -> SharedInbox.AckStatus? {
        let sem = DispatchSemaphore(value: 0)
        guard cancelState.registerWaiter(sem) else { return nil }
        defer { cancelState.unregisterWaiter(sem) }
        let box = AckBox()
        let cancelConn = SharedInboxClient.sendBatch(staged, to: endpoint, queue: handoffQueue) { ack in
            box.set(ack)
            sem.signal()
        }
        cancelState.setSocketCancel(cancelConn)
        sem.wait()
        cancelState.setSocketCancel(nil)
        return cancelState.isCancelled ? nil : box.get()
    }

    private func handoffToHostApp(_ staged: [SharedInboxClient.StagedFile]) {
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Sill share handoff") { [weak self] expired in
            guard let self else { return }
            if expired {
                self.cancelState.cancel()
                self.cleanupStaging()
                return
            }
            guard !self.cancelState.isCancelled else { return }

            let completeSuccess: () -> Void = { [weak self] in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.cleanupStaging()
                    self.extensionContext?.completeRequest(returningItems: nil)
                }
            }

            // 1. Fast path: try existing Keychain endpoint (`0.45s` user-space liveness handshake).
            if let existing = SharedInbox.loadEndpoint(),
               let ack = self.attemptSend(staged, to: existing),
               ack != .rejected {
                if ack == .receivedVisible {
                    completeSuccess()
                } else {
                    DispatchQueue.main.async { [weak self] in
                        self?.openHostURL(wakeOnly: false) { completeSuccess() }
                    }
                }
                return
            }
            guard !self.cancelState.isCancelled else { return }

            // 2. Cold-start / suspended path: wake Sill first, then stream once its listener is ready.
            let wokeSem = DispatchSemaphore(value: 0)
            if self.cancelState.registerWaiter(wokeSem) {
                DispatchQueue.main.async { [weak self] in
                    self?.openHostURL(wakeOnly: true) { wokeSem.signal() }
                }
                _ = wokeSem.wait(timeout: .now() + 1.5)
                self.cancelState.unregisterWaiter(wokeSem)
            }

            let deadline = Date().addingTimeInterval(6.0)
            while Date() < deadline && !self.cancelState.isCancelled {
                if let ep = SharedInbox.loadEndpoint(),
                   let ack = self.attemptSend(staged, to: ep),
                   ack != .rejected {
                    completeSuccess()
                    return
                }
                Thread.sleep(forTimeInterval: 0.08)
            }

            self.fail(message: "Couldn’t reach Sill. Open Sill once and try sharing again.")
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
            guard let cgImage = image.cgImage,
                  let imgDest = CGImageDestinationCreateWithURL(dest as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                if let data = image.pngData() {
                    ok = (try? data.write(to: dest, options: .atomic)) != nil
                }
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
            // Never materialize a movie as in-memory Data (120 MB JetSam limit).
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
        let sem = DispatchSemaphore(value: 0)
        provider.loadItem(forTypeIdentifier: typeID, options: nil) { item, _ in
            defer { sem.signal() }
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
        _ = sem.wait(timeout: .now() + 30.0)
    }

    private func openHostURL(wakeOnly: Bool, completion: @escaping () -> Void) {
        var called = false
        let finish = {
            DispatchQueue.main.async {
                guard !called else { return }
                called = true
                completion()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { finish() }

        guard let url = SharedInbox.openHostURL(wakeOnly: wakeOnly) else {
            finish()
            return
        }
        let openSel = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if current.responds(to: openSel),
               let method = class_getInstanceMethod(type(of: current), openSel) {
                typealias OpenFn = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, (@convention(block) (Bool) -> Void)?) -> Void
                let imp = method_getImplementation(method)
                let call = unsafeBitCast(imp, to: OpenFn.self)
                call(current, openSel, url as NSURL, [:] as NSDictionary) { _ in finish() }
                return
            }
            responder = current.next
        }
        extensionContext?.open(url) { _ in finish() }
    }
}
