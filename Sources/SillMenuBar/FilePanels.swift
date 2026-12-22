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
/// Where a pick's panel shows (FilesMenu.pickPlace): a desktop's capture leaves Sill's own windows out, and a window's
/// capture has that window alone, so the panel is in a device's picture only while a desktop streams and its window
/// belongs to another process (spike S0's question, which `owner` reads from the window list and the log says). Then
/// it moves to the display the devices are shown; otherwise it stays where macOS puts it, for the person at the Mac,
/// whom the device's chip names ("Choose files on ‹Mac›"); and while this Mac's screen is dark (nobody could see it at
/// all) it closes at once and the device is told why (`FileReason.dark`). Main actor.
@MainActor
final class FilePanels {
    private enum Key: Hashable {
        /// The menu's panel for a device, by its paired key.
        case send(Data)
        /// A device's pick, by its transfer.
        case pick(ObjectIdentifier, UInt32)
    }

    private var open: [Key: NSOpenPanel] = [:]

    /// Send Files to ‹device›…: the panel, its choice offered to `target`'s device. The same device's panel already up
    /// comes forward instead.
    func send(to target: HostStatusSnapshot.FileTarget, coordinator: StreamCoordinator?) {
        let key = Key.send(target.key)
        if let up = open[key] { bringForward(up); return }
        let panel = Self.panel(title: FilesMenu.panelTitle(device: target.name), message: FilesMenu.panelNote)
        open[key] = panel
        bringForward(nil)
        panel.begin { [weak self, weak coordinator] response in
            self?.open[key] = nil
            guard response == .OK else { return }
            coordinator?.sendFiles(panel.urls, to: target)
        }
    }

    /// A device's Get Files: the panel with what it asked, its choice the pick's answer (none: nothing chosen).
    func pick(device id: ObjectIdentifier, name: String, transfer: UInt32, view: StreamCoordinator.FilesPickView,
              coordinator: StreamCoordinator?) {
        let key = Key.pick(id, transfer)
        guard open[key] == nil else { return }
        let panel = Self.panel(title: FilesMenu.panelTitle(device: name),
                               message: FilesMenu.pickMessage(device: name) + " " + FilesMenu.panelNote)
        open[key] = panel
        bringForward(nil)
        panel.begin { [weak self, weak coordinator] response in
            // Closed by `close` (FileHub's reasons) or here as nobody could see it: the device has its answer already.
            guard self?.open.removeValue(forKey: key) != nil else { return }
            coordinator?.answerFilesPick(device: id, transfer: transfer, urls: response == .OK ? panel.urls : [])
        }
        // Where it goes, once its window is up (an out-of-process panel's comes a moment later).
        Task { @MainActor [weak self, weak coordinator] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, self.open[key] === panel else { return }
            let owner = Self.owner(panel)
            let place = FilesMenu.pickPlace(stream: view.stream, dark: view.dark, panelInStreams: owner.inStreams)
            print(FilesMenu.pickPanelLine(device: name, owner: owner.words, place: place))
            switch place {
            case .streamed:
                if let d = view.display { Self.move(panel, toDisplay: d) }
            case .mac:
                break
            case .refuse:
                self.open[key] = nil
                panel.cancel(nil)
                coordinator?.refuseFilesPick(device: id, transfer: transfer)
            }
        }
    }

    /// Whose window the panel is, from the window list (no grant needed for a window's owner): another process's
    /// panel service on screen now (in a desktop's capture), Sill's own (left out of every capture), or not known.
    private static func owner(_ panel: NSOpenPanel) -> (inStreams: Bool?, words: String) {
        let me = getpid()
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        let service = list.first { w in
            let pid = w[kCGWindowOwnerPID as String] as? Int32
            let owner = (w[kCGWindowOwnerName as String] as? String) ?? ""
            return pid != me && (owner.contains("openAndSavePanelService") || owner.contains("Open and Save Panel"))
        }
        if service != nil { return (true, "the panel service's window") }
        let number = panel.windowNumber
        if number > 0, list.contains(where: { ($0[kCGWindowNumber as String] as? Int) == number && ($0[kCGWindowOwnerPID as String] as? Int32) == me }) {
            return (false, "Sill's own window")
        }
        return (nil, "a window not found on screen")
    }

    /// The panel centred on the display the devices are shown (an NSScreen by its display ID).
    private static func move(_ panel: NSOpenPanel, toDisplay id: UInt32) {
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }) else { return }
        let area = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2))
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

    /// Files only, several at once, aliases followed to what they point at. A document saved as a package can be
    /// chosen (it goes as a .zip: FilesMenu.sends); an app is dimmed, and the panel's note says so.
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

/// Dims apps in Sill's Open panels (FilesMenu.sends); folders stay enabled so they open, and cannot be chosen.
private final class FilesOnly: NSObject, NSOpenSavePanelDelegate {
    func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
        FileItems.kind(url) != .app
    }
}
