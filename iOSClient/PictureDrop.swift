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

        static func footnote(mac: String) -> String {
            "Also turn on “Let devices drop files into apps” in Sill’s Settings on \(mac). Its pointer moves for each drop."
        }
    }

    private static let copyQueue = DispatchQueue(label: "sill.picture.drop.copy", qos: .userInitiated, attributes: .concurrent)
    private static let copySlots = DispatchSemaphore(value: 4)

    /// Claims every dragged item's file representation synchronously inside `performDrop` (as UIKit's
    /// `UIDropSession` contract requires for 5+ items), copies them into Sill's outbox, and starts one transfer.
    static func send(items: [UIDragItem], drop: FileTransfer.Point?, client: StreamClient) {
        guard !items.isEmpty else { return }
        let names = items.map { ($0.itemProvider.suggestedName).flatMap { $0.isEmpty ? nil : $0 } ?? "File" }
        guard items.count <= FilePolicy.maxFiles else {
            client.showFilesLocally(.stopped(reason: FileReason.tooMany.rawValue, message: nil, byPeer: false, name: nil),
                                    names: Array(names.prefix(3)))
            return
        }
        client.cancelLoadingProgress()
        client.filesLocalToken += 1
        let token = client.filesLocalToken
        client.showFilesLocally(.preparing, names: names)

        let progresses = load(items, isCancelled: { [weak client] in
            client?.filesLocalToken != token
        }) { [weak client] sources, failedReason, failedName in
            guard let client else {
                for s in sources { DeviceFiles.deleteOwnCopy(s.url) }
                return
            }
            client.filesLoadingProgress = []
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
        client.filesLoadingProgress = progresses
    }

    /// Chooses the provider's primary concrete `UTType` identifier: skips Live Photo bundles, directories/packages,
    /// and bare web URLs; respects the provider's own registered order among concrete types so a document's primary
    /// representation (e.g. `.rtf`) is never replaced by a secondary preview (e.g. `.pdf`).
    static func preferredTypeIdentifier(for provider: NSItemProvider) -> String? {
        let usable = provider.registeredTypeIdentifiers.filter { id in
            guard let ut = UTType(id) else { return false }
            if ut.conforms(to: .livePhoto) || ut.conforms(to: .directory) || ut.conforms(to: .folder) || ut.conforms(to: .package) {
                return false
            }
            if ut.conforms(to: .url) && !ut.conforms(to: .fileURL) {
                return false
            }
            return true
        }
        let genericSupertypes: Set<UTType> = [.item, .content, .compositeContent, .data, .fileURL]
        if let specific = usable.first(where: { id in
            guard let ut = UTType(id) else { return false }
            return !genericSupertypes.contains(ut)
        }) {
            return specific
        }
        return usable.first
    }

    static func load(
        _ items: [UIDragItem],
        isCancelled: @escaping @Sendable () -> Bool,
        done: @escaping ([DeviceFiles.Source], _ failedReason: String?, _ failedName: String?) -> Void
    ) -> [Progress] {
        let fm = FileManager.default
        let folder = DeviceFiles.outbox.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)

        let lock = NSLock()
        var slots = [DeviceFiles.Source?](repeating: nil, count: items.count)
        var taken = Set<String>()
        var firstFailure: (reason: String, name: String)?
        var remaining = items.count
        var progresses: [Progress] = []

        let completeOne: @Sendable (Int, DeviceFiles.Source?, (String, String)?) -> Void = { index, src, err in
            let (allDone, fail, collected) = lock.withLock { () -> (Bool, (reason: String, name: String)?, [DeviceFiles.Source]) in
                if let src { slots[index] = src }
                if let err, firstFailure == nil { firstFailure = err }
                remaining -= 1
                guard remaining == 0 else { return (false, nil, []) }
                return (true, firstFailure, slots.compactMap { $0 })
            }
            guard allDone else { return }
            DispatchQueue.main.async {
                if collected.isEmpty { try? FileManager.default.removeItem(at: folder) }
                done(collected, fail?.reason, fail?.name)
            }
        }

        // Synchronously initiate `loadFileRepresentation` for EVERY item before `performDrop` returns.
        for (index, dragItem) in items.enumerated() {
            let provider = dragItem.itemProvider
            let fallbackBase = "Item \(index + 1)"
            let rawSuggested = provider.suggestedName.flatMap { $0.isEmpty ? nil : $0 }

            guard let typeID = preferredTypeIdentifier(for: provider) else {
                completeOne(index, nil, (FileReason.cantRead.rawValue, rawSuggested ?? fallbackBase))
                continue
            }
            let loadedUT = UTType(typeID)
            let preferredExt = loadedUT?.preferredFilenameExtension

            let progress = provider.loadFileRepresentation(forTypeIdentifier: typeID) { url, _ in
                if isCancelled() {
                    completeOne(index, nil, (FileReason.cancelled.rawValue, rawSuggested ?? fallbackBase))
                    return
                }
                guard let url else {
                    completeOne(index, nil, (FileReason.cantRead.rawValue, rawSuggested ?? fallbackBase))
                    return
                }
                let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if vals?.isDirectory == true || vals?.isPackage == true {
                    completeOne(index, nil, (DeviceFilesCopy.folderReason, rawSuggested ?? url.lastPathComponent))
                    return
                }
                let urlStem = url.deletingPathExtension().lastPathComponent
                let base = rawSuggested ?? (urlStem.isEmpty ? fallbackBase : urlStem)
                let ext = preferredExt ?? (url.pathExtension.isEmpty ? nil : url.pathExtension)
                let composed = composeFilename(base: base, preferredExtension: ext, loadedType: loadedUT)
                let name = lock.withLock { () -> String in
                    let wanted = FileNames.clean(composed)
                    let unique = FileNames.unique(wanted) { taken.contains($0.lowercased()) } ?? UUID().uuidString
                    taken.insert(unique.lowercased())
                    return unique
                }
                let copy = folder.appendingPathComponent(name)
                copySlots.wait()
                defer { copySlots.signal() }
                if isCancelled() {
                    completeOne(index, nil, (FileReason.cancelled.rawValue, base))
                    return
                }
                do {
                    try FileManager.default.copyItem(at: url, to: copy)
                } catch {
                    completeOne(index, nil, (FileReason.cantRead.rawValue, base))
                    return
                }
                completeOne(index, DeviceFiles.Source(url: copy, name: name, ownCopy: true, type: typeID), nil)
            }
            progresses.append(progress)
        }

        return progresses
    }

    private static func composeFilename(base: String, preferredExtension: String?, loadedType: UTType?) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = trimmed.isEmpty ? "File" : trimmed
        guard let ext = preferredExtension?.trimmingCharacters(in: CharacterSet(charactersIn: ".")),
              !ext.isEmpty else { return stem }
        let existing = (stem as NSString).pathExtension
        if !existing.isEmpty {
            if existing.caseInsensitiveCompare(ext) == .orderedSame {
                return stem
            }
            if let existingUT = UTType(filenameExtension: existing), existingUT.isDeclared {
                if let loadedType {
                    if loadedType.conforms(to: existingUT) || existingUT.conforms(to: loadedType) {
                        return stem
                    }
                } else {
                    return stem
                }
            }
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
        let dropPoint: FileTransfer.Point?
        if PictureDrop.dropIntoApps {
            if let overlay = view as? InputOverlayView {
                dropPoint = overlay.normalizedDropPoint(pt)
            } else if let pad = view as? TrackpadSurface {
                dropPoint = pad.dropPoint?(pad, pt)
            } else {
                dropPoint = nil
            }
        } else {
            dropPoint = nil
        }
        onDropItems(session.items, dropPoint)
    }
}
