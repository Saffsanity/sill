import Foundation
import UIKit
import UniformTypeIdentifiers
import StreamProtocol

/// Dragging files, photos, or videos from another app (Photos, Files, Safari, WeChat in Split View on iPad
/// or iPhone Duo) directly onto the streamed picture (docs/files-plan.md §8.3).
enum PictureDrop {
    static let dropIntoAppsKey = "Sill.dropIntoApps"
    static let defaultOn = false

    static var dropIntoApps: Bool {
        get {
            UserDefaults.standard.object(forKey: dropIntoAppsKey) != nil
                ? UserDefaults.standard.bool(forKey: dropIntoAppsKey)
                : defaultOn
        }
        set { UserDefaults.standard.set(newValue, forKey: dropIntoAppsKey) }
    }

    enum Copy {
        static let title = "Drop Files Into Apps"
    }

    /// Loads dragged items into Sill's outbox before UIKit reclaims their temporary representations, then
    /// starts a single file transfer (with `drop` when dropped inside the picture with `Drop Files Into Apps` on).
    static func send(items: [UIDragItem], drop: FileTransfer.Point?, client: StreamClient) {
        guard !items.isEmpty else { return }
        let names = items.map { ($0.itemProvider.suggestedName).flatMap { $0.isEmpty ? nil : $0 } ?? "File" }
        guard items.count <= FilePolicy.maxFiles else {
            client.showFilesLocally(.stopped(reason: FileReason.tooMany.rawValue, message: nil, byPeer: false, name: nil),
                                    names: Array(names.prefix(3)))
            return
        }
        client.showFilesLocally(.preparing, names: names)
        let token = client.filesLocalToken
        load(items) { sources, failedReason, failedName in
            guard client.filesLocalToken == token else {
                for s in sources { DeviceFiles.deleteOwnCopy(s.url) }
                return
            }
            if let reason = failedReason {
                for s in sources { DeviceFiles.deleteOwnCopy(s.url) }
                client.showFilesLocally(.stopped(reason: reason, message: nil, byPeer: false,
                                                 name: failedName.map { FileNames.clean($0) }), names: names)
                return
            }
            client.sendFiles(sources, drop: drop)
        }
    }

    /// Chooses the best concrete `UTType` identifier registered on `provider`: skips Live Photo bundles,
    /// directories/packages, and bare web URLs; prefers movies/images/concrete data types.
    static func preferredTypeIdentifier(for provider: NSItemProvider) -> String? {
        let registered = provider.registeredTypeIdentifiers
        let usable = registered.filter { id in
            guard let ut = UTType(id) else { return false }
            if ut.conforms(to: .livePhoto) || ut.conforms(to: .directory) || ut.conforms(to: .folder) || ut.conforms(to: .package) {
                return false
            }
            if ut.conforms(to: .url) && !ut.conforms(to: .fileURL) {
                return false
            }
            return true
        }
        if let media = usable.first(where: { id in
            guard let ut = UTType(id) else { return false }
            return ut.conforms(to: .movie) || ut.conforms(to: .image) || ut.conforms(to: .pdf) || ut.conforms(to: .audio)
        }) {
            return media
        }
        if let data = usable.first(where: { id in
            guard let ut = UTType(id) else { return false }
            return ut.conforms(to: .data) && !ut.conforms(to: .url)
        }) {
            return data
        }
        return usable.first(where: { id in
            guard let ut = UTType(id) else { return false }
            return ut.conforms(to: .fileURL) || (ut.conforms(to: .item) && !ut.conforms(to: .url))
        })
    }

    static func load(_ items: [UIDragItem],
                     done: @escaping ([DeviceFiles.Source], _ failedReason: String?, _ failedName: String?) -> Void) {
        let fm = FileManager.default
        let folder = DeviceFiles.outbox.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)

        let lock = NSLock()
        var slots = [DeviceFiles.Source?](repeating: nil, count: items.count)
        var taken = Set<String>()
        var firstFailure: (reason: String, name: String)?
        var nextIndex = 0
        var active = 0
        var finished = false
        let maxConcurrent = 4

        func launchMore() {
            while true {
                lock.lock()
                if finished {
                    lock.unlock()
                    return
                }
                if firstFailure != nil || nextIndex >= items.count {
                    if active == 0 && !finished {
                        finished = true
                        let fail = firstFailure
                        let collected = slots.compactMap { $0 }
                        lock.unlock()
                        DispatchQueue.main.async {
                            if collected.isEmpty { try? fm.removeItem(at: folder) }
                            done(collected, fail?.reason, fail?.name)
                        }
                    } else {
                        lock.unlock()
                    }
                    return
                }
                let index = nextIndex
                nextIndex += 1
                active += 1
                lock.unlock()

                let provider = items[index].itemProvider
                let fallbackBase = "Item \(index + 1)"
                let rawSuggested = provider.suggestedName.flatMap { $0.isEmpty ? nil : $0 }

                let completeOne: (DeviceFiles.Source?, (String, String)?) -> Void = { src, err in
                    lock.lock()
                    active -= 1
                    if let src { slots[index] = src }
                    if let err, firstFailure == nil { firstFailure = err }
                    let canNext = active < maxConcurrent
                    lock.unlock()
                    if canNext { launchMore() }
                }

                guard let typeID = preferredTypeIdentifier(for: provider) else {
                    completeOne(nil, (FileReason.cantRead.rawValue, rawSuggested ?? fallbackBase))
                    continue
                }
                let preferredExt = UTType(typeID)?.preferredFilenameExtension
                _ = provider.loadFileRepresentation(forTypeIdentifier: typeID) { url, _ in
                    guard let url else {
                        completeOne(nil, (FileReason.cantRead.rawValue, rawSuggested ?? fallbackBase))
                        return
                    }
                    let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                    if vals?.isDirectory == true || vals?.isPackage == true {
                        completeOne(nil, (DeviceFilesCopy.folderReason, rawSuggested ?? url.lastPathComponent))
                        return
                    }
                    let urlStem = url.deletingPathExtension().lastPathComponent
                    let base = rawSuggested ?? (urlStem.isEmpty ? fallbackBase : urlStem)
                    let ext = preferredExt ?? (url.pathExtension.isEmpty ? nil : url.pathExtension)
                    let composed = composeFilename(base: base, preferredExtension: ext)
                    lock.lock()
                    let wanted = FileNames.clean(composed)
                    let name = FileNames.unique(wanted) { taken.contains($0.lowercased()) } ?? UUID().uuidString
                    taken.insert(name.lowercased())
                    lock.unlock()
                    let copy = folder.appendingPathComponent(name)
                    do {
                        try fm.copyItem(at: url, to: copy)
                    } catch {
                        completeOne(nil, (FileReason.cantRead.rawValue, base))
                        return
                    }
                    completeOne(DeviceFiles.Source(url: copy, name: name, ownCopy: true, type: typeID), nil)
                }

                lock.lock()
                let full = active >= maxConcurrent
                lock.unlock()
                if full { return }
            }
        }

        launchMore()
    }

    private static func composeFilename(base: String, preferredExtension: String?) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = trimmed.isEmpty ? "File" : trimmed
        guard let ext = preferredExtension?.trimmingCharacters(in: CharacterSet(charactersIn: ".")),
              !ext.isEmpty else { return stem }
        let existing = (stem as NSString).pathExtension
        if !existing.isEmpty, existing.caseInsensitiveCompare(ext) == .orderedSame {
            return stem
        }
        if !existing.isEmpty, UTType(filenameExtension: existing) != nil {
            return stem
        }
        return "\(stem).\(ext)"
    }

    static func makeDelegate(for client: StreamClient) -> PictureDropController {
        let controller = PictureDropController()
        controller.canAccept = { [weak client] in client?.filesOffering == .yes }
        controller.onDropItems = { [weak client] items, point in
            guard let client else { return }
            send(items: items, drop: point, client: client)
        }
        return controller
    }
}

final class PictureDropController: NSObject, UIDropInteractionDelegate {
    var canAccept: () -> Bool = { false }
    var onDropItems: ([UIDragItem], FileTransfer.Point?) -> Void = { _, _ in }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        guard session.localDragSession == nil else { return false }
        let hasFolder = session.items.contains { item in
            item.itemProvider.registeredTypeIdentifiers.contains { id in
                guard let ut = UTType(id) else { return false }
                return ut.conforms(to: .folder) || ut.conforms(to: .directory)
            } && PictureDrop.preferredTypeIdentifier(for: item.itemProvider) == nil
        }
        if hasFolder { return false }
        return session.items.contains { PictureDrop.preferredTypeIdentifier(for: $0.itemProvider) != nil }
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        UIDropProposal(operation: canAccept() ? .copy : .forbidden)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        guard canAccept(), let view = interaction.view else { return }
        let pt = session.location(in: view)
        let dropPoint = PictureDrop.dropIntoApps ? (view as? InputOverlayView)?.normalizedDropPoint(pt) : nil
        onDropItems(session.items, dropPoint)
    }
}
