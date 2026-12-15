import AppKit
import SillHostCore
import StreamProtocol

/// Sill's Open panels for files to a device (docs/files-plan.md §7.5): Send Files to ‹device›… from the status menu,
/// and a device's own Get Files from ‹Mac›…, which the host hands over (`StreamCoordinator.onFilesPick`). Each panel
/// takes files only (several, no folders), is started with `begin`, never `runModal` (the modal-loop rule), and
/// brings Sill in front so the panel is the window in front. The menu's choice goes to the device, which asks its
/// person first unless they turned that off; a pick's goes without asking. FileHub closes a pick's panel when its
/// 3 minutes run out, the device leaves or cancels, the Mac locks or Share files with devices goes off (`close`).
///
/// The panel shows on the Mac's own screen. Whether a device sees it in its stream is spike S0's question (which
/// process owns the panel's window): Sill leaves its own windows out of every stream, so a panel of Sill's process
/// does not reach the device yet. Main actor.
@MainActor
final class FilePanels {
    private enum Key: Hashable {
        /// The menu's panel for a device.
        case send(ObjectIdentifier)
        /// A device's pick, by its transfer.
        case pick(ObjectIdentifier, UInt32)
    }

    private var open: [Key: NSOpenPanel] = [:]

    /// Send Files to ‹device›…: the panel, its choice offered to device `id` (`name`, its short name). The same
    /// device's panel already up comes forward instead.
    func send(to id: ObjectIdentifier, name: String, coordinator: StreamCoordinator?) {
        let key = Key.send(id)
        if let up = open[key] { bringForward(up); return }
        let panel = Self.panel(title: FilesMenu.panelTitle(device: name), message: nil)
        open[key] = panel
        bringForward(nil)
        panel.begin { [weak self, weak coordinator] response in
            self?.open[key] = nil
            guard response == .OK else { return }
            coordinator?.sendFiles(panel.urls, toDevice: id)
        }
    }

    /// A device's Get Files: the panel with what it asked, its choice the pick's answer (none: nothing chosen).
    func pick(device id: ObjectIdentifier, name: String, transfer: UInt32, coordinator: StreamCoordinator?) {
        let key = Key.pick(id, transfer)
        guard open[key] == nil else { return }
        let panel = Self.panel(title: FilesMenu.panelTitle(device: name), message: FilesMenu.pickMessage(device: name))
        open[key] = panel
        bringForward(nil)
        panel.begin { [weak self, weak coordinator] response in
            // Closed by `close` (FileHub's reasons): the hub has answered the device already.
            guard self?.open.removeValue(forKey: key) != nil else { return }
            coordinator?.answerFilesPick(device: id, transfer: transfer, urls: response == .OK ? panel.urls : [])
        }
    }

    /// FileHub closed device `id`'s pick: its panel goes, answering nothing (the device was told why).
    func close(device id: ObjectIdentifier, transfer: UInt32) {
        guard let panel = open.removeValue(forKey: .pick(id, transfer)) else { return }
        panel.cancel(nil)
    }

    /// Sill in front, and the panel with it when it is up already.
    private func bringForward(_ panel: NSOpenPanel?) {
        NSApp.activate()
        panel?.makeKeyAndOrderFront(nil)
    }

    /// The panels' delegate (the panel holds it weakly).
    private static let filesOnly = FilesOnly()

    /// Files only, several at once, aliases followed to what they point at. A package (an app, a document saved as
    /// a folder) is dimmed: FileHub sends regular files alone, and one folder refuses the whole offer.
    private static func panel(title: String, message: String?) -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = FilesMenu.panelPrompt
        if let message { panel.message = message }
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.resolvesAliases = true
        panel.treatsFilePackagesAsDirectories = false
        panel.delegate = filesOnly
        return panel
    }
}

/// Dims packages in Sill's Open panels; folders stay enabled so they open.
private final class FilesOnly: NSObject, NSOpenSavePanelDelegate {
    func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isPackageKey]))?.isPackage != true
    }
}
