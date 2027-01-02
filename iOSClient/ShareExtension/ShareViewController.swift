import UIKit
import UniformTypeIdentifiers

/// The share sheet can finish with Sill closed. Only the app asks which Mac to send to.
final class ShareViewController: UIViewController {
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let status = UILabel()
    private let button = UIButton(configuration: .tinted())
    private var work: Task<Void, Never>?
    private var committed = false

    override func viewDidLoad() {
        super.viewDidLoad()
        preferredContentSize = CGSize(width: 360, height: 208)
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(red: 31/255, green: 33/255, blue: 38/255, alpha: 1)
        view.tintColor = UIColor(red: 155/255, green: 183/255, blue: 1, alpha: 1)
        status.font = .preferredFont(forTextStyle: .headline)
        status.adjustsFontForContentSizeCategory = true
        status.textAlignment = .center
        status.numberOfLines = 0
        status.text = String(localized: "Saving to Sill…")
        spinner.startAnimating()
        button.configuration?.cornerStyle = .capsule
        button.configuration?.title = String(localized: "Cancel")
        button.addTarget(self, action: #selector(close), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [spinner, status, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
        ])
        work = Task { await save() }
    }

    @objc private func close() {
        work?.cancel()
        if committed {
            extensionContext?.completeRequest(returningItems: nil)
        } else {
            extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
        }
    }

    private func save() async {
        do {
            let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
            let providers = items.flatMap { $0.attachments ?? [] }
            guard (1...ShareHandoff.maxFiles).contains(providers.count),
                  let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: QuickOpen.group)
            else { throw ShareHandoff.Failure.invalid }
            let inbox = try ShareHandoff(container: container)
            try inbox.cleanStaging()
            var draft = try inbox.begin()
            defer { if !committed { draft.cancel() } }
            for provider in providers {
                draft = try await Attachment.copy(provider, into: draft)
                try Task.checkCancellation()
            }
            try inbox.commit(draft)
            committed = true
            // A hint for an already visible window on iPad. No data or authority travels with it.
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                CFNotificationName(ShareHandoff.changed as CFString), nil, nil, true)
            status.text = String(localized: "Saved. Open Sill to send to your Mac.")
        } catch {
            if Task.isCancelled { return }
            status.text = String(localized: "Couldn’t save to Sill. Try sharing fewer files.")
        }
        spinner.stopAnimating()
        spinner.isHidden = true
        button.configuration?.title = String(localized: "Done")
        UIAccessibility.post(notification: .announcement, argument: status.text)
    }
}

private enum Attachment {
    typealias Draft = ShareHandoff.Draft

    /// Prefer the original file, even for a large video. Finish copying before returning the temporary URL.
    static func copy(_ provider: NSItemProvider, into draft: Draft) async throws -> Draft {
        let types = provider.registeredTypeIdentifiers.compactMap { UTType($0) }
        let media = types.first {
            !$0.conforms(to: .livePhoto) && ($0.conforms(to: .image) || $0.conforms(to: .movie) || $0.conforms(to: .pdf))
        }
        let file = types.first { $0.conforms(to: .fileURL) }
        let data = types.first { $0.conforms(to: .data) && !$0.conforms(to: .url) && !$0.conforms(to: .livePhoto) }
        guard let type = media ?? file ?? data,
              !types.contains(where: { $0.conforms(to: .directory) && !$0.conforms(to: .livePhoto) }),
              file != nil || !types.contains(where: { $0.conforms(to: .url) }) else { throw ShareHandoff.Failure.invalid }
        let suggested = provider.suggestedName
        if !type.conforms(to: .fileURL) {
            let result: Draft? = try await withCheckedThrowingContinuation { continuation in
                provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                    guard let url else { continuation.resume(returning: nil); return }
                    continuation.resume(with: Result { try add(url, suggested, type, draft) })
                }
            }
            if let result { return result }
        }
        // Files may offer only a security-scoped URL. Screenshot previews may offer only a UIImage.
        try Task.checkCancellation()
        let fallback = file ?? type
        guard !fallback.conforms(to: .movie) else { throw ShareHandoff.Failure.invalid }
        return try await withCheckedThrowingContinuation { continuation in
            provider.loadItem(forTypeIdentifier: fallback.identifier, options: nil) { item, _ in
                continuation.resume(with: Result {
                    if let url = item as? URL { return try add(url, suggested, type, draft) }
                    guard !fallback.conforms(to: .fileURL) else { throw ShareHandoff.Failure.invalid }
                    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    defer { try? FileManager.default.removeItem(at: tmp) }
                    let actual: UTType
                    if let image = item as? UIImage, let png = image.pngData() {
                        try png.write(to: tmp)
                        actual = .png
                    } else if let data = item as? Data, data.count <= 32 * 1024 * 1024 {
                        try data.write(to: tmp)
                        actual = type
                    } else { throw ShareHandoff.Failure.invalid }
                    return try add(tmp, suggested ?? "File", actual, draft)
                })
            }
        }
    }

    private static func add(_ url: URL, _ suggested: String?, _ type: UTType, _ draft: Draft) throws -> Draft {
        guard url.isFileURL else { throw ShareHandoff.Failure.invalid }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // A provider cannot nominate the group's own files (in particular the widget shelf).
        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: QuickOpen.group),
           url.resolvingSymlinksInPath().path.hasPrefix(group.resolvingSymlinksInPath().path + "/") {
            throw ShareHandoff.Failure.invalid
        }
        var name = suggested.flatMap { $0.isEmpty ? nil : $0 } ?? url.lastPathComponent
        let ext = (name as NSString).pathExtension
        if let preferred = type.preferredFilenameExtension, !type.conforms(to: .url),
           UTType(filenameExtension: ext)?.conforms(to: type) != true {
            let hasKnownExtension = UTType(filenameExtension: ext)?.isDeclared == true
            name = (hasKnownExtension ? (name as NSString).deletingPathExtension : name) + "." + preferred
        } else if ext.isEmpty && !url.pathExtension.isEmpty {
            name += "." + url.pathExtension
        }
        var next = draft
        try next.add(url, as: name)
        return next
    }
}
