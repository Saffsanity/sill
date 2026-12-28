import AppKit
import ApplicationServices
import SillHostCore
import StreamProtocol

/// Sill's Open panels for files to a device (docs/files-plan.md §7.5): Send Files to ‹device›… from the status menu,
/// and a device's own Get Files from ‹Mac›…, which the host hands over (`StreamCoordinator.onFilesPick`). Each panel
/// takes files only (several, no folders), is started with `begin`, never `runModal` (the modal-loop rule), and
/// brings Sill in front so the panel is the window in front. The menu's choice goes to the device, which asks its
/// person first unless they turned that off; a pick's goes without asking. FileHub closes a pick's panel when its
/// 3 minutes run out, the device leaves or cancels, the Mac locks or Share files with devices goes off (`close`).
///
/// A pick's panel comes up on the display the devices are shown, in their picture (PickPanel's rules; the picture is the
/// host's, `showFilesPick`): in the middle of it, above every app's windows, on every Space and over a full-screen app, with
/// Sill active so typing goes to it, and it goes along when a device steps the Desktop to another display (`follow`). Once it
/// is gone, the app that was in front before it is again, unless somebody went on to another meanwhile. Main actor.
@MainActor
final class FilePanels {
    private enum Key: Hashable {
        /// The menu's panel for a device, by its paired key.
        case send(Data)
        /// A device's pick, by its transfer.
        case pick(ObjectIdentifier, UInt32)
    }

    private var open: [Key: NSOpenPanel] = [:]
    /// The app that was in front as a pick's panel came.
    private var before: [Key: NSRunningApplication] = [:]
    /// A pick's panel on its way to the display the Desktop shows now.
    private var following: Task<Void, Never>?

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

    // MARK: A device's Get Files

    /// The panel for a device's pick, with what it asked, its choice the pick's answer (none: nothing chosen). `view`: what
    /// the devices are shown, which says where it goes.
    func pick(device id: ObjectIdentifier, name: String, transfer: UInt32, view: PickPanel.View, coordinator: StreamCoordinator?) {
        let key = Key.pick(id, transfer)
        guard open[key] == nil else { return }
        let display: UInt32?
        switch PickPanel.place(view) {
        case .picture(let d, _): display = d
        case .mac: display = nil
        case .refuse: coordinator?.refuseFilesPick(device: id, transfer: transfer); return
        }
        let panel = Self.panel(title: FilesMenu.panelTitle(device: name),
                               message: FilesMenu.pickMessage(device: name) + sentenceGap + FilesMenu.panelNote)
        Self.aboveAll(panel)
        open[key] = panel
        DeviceKeyGuard.picks.add(panel)         // the devices see this one, and type in it
        before[key] = NSWorkspace.shared.frontmostApplication
        bringForward(nil)
        panel.begin { [weak self, weak coordinator] response in
            DeviceKeyGuard.picks.remove(panel)
            // Closed by `close` (the host's reasons) or below as nobody could see it: the device has its answer already.
            guard let self, self.open.removeValue(forKey: key) != nil else { return }
            coordinator?.answerFilesPick(device: id, transfer: transfer, urls: response == .OK ? panel.urls : [])
            self.giveBack(key)
        }
        Task { @MainActor [weak self, weak coordinator] in
            guard let self, await self.settled(panel, key, on: display) else { return }
            let stays = await coordinator?.showFilesPick(device: id, transfer: transfer, window: panel.windowNumber, display: display) ?? false
            guard self.open[key] === panel else { return }
            if !stays { self.end(key) }
        }
    }

    /// The panel once it is up: on `display` (nil: where macOS put it), in front, with the keys. macOS draws it in another
    /// process, which gives it its size a moment after it opens, so it is looked at every 50 ms until it has stayed where it
    /// belongs three looks running (2 s at most). False when it closed meanwhile.
    private func settled(_ panel: NSOpenPanel, _ key: Key, on display: UInt32?) async -> Bool {
        var still = 0
        for _ in 0..<40 where still < 3 {
            try? await Task.sleep(for: .milliseconds(50))
            guard open[key] === panel else { return false }
            guard panel.isVisible, panel.windowNumber > 0 else { continue }
            still = display.map { Self.place(panel, on: $0) } ?? true ? still + 1 : 0
        }
        Self.aboveAll(panel)
        if !NSApp.isActive { Self.activateSill() }
        panel.makeKeyAndOrderFront(nil)
        if !panel.isKeyWindow { panel.orderFrontRegardless() }
        try? await Task.sleep(for: .milliseconds(100))
        guard open[key] === panel else { return false }
        print(PickPanel.frontLine(active: NSApp.isActive, key: panel.isKeyWindow))
        return true
    }

    /// Above every app's windows while the pick lasts, whichever Space or full-screen app that display shows.
    private static func aboveAll(_ panel: NSOpenPanel) {
        panel.level = .modalPanel
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
    }

    /// Whether the panel is wholly inside the display's usable area; if not, it goes to the middle of it (a display macOS has
    /// only just made is no screen of AppKit's yet: false, asked again).
    private static func place(_ panel: NSOpenPanel, on display: UInt32) -> Bool {
        guard let area = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == display
        })?.visibleFrame else { return false }
        guard !PickPanel.isPlaced(panel.frame, in: area) else { return true }
        let size = PickPanel.size(panel.frame.size, in: area)
        if size != panel.frame.size { panel.setFrame(NSRect(origin: panel.frame.origin, size: size), display: true) }
        panel.setFrameOrigin(PickPanel.origin(panel.frame.size, in: area))
        return false
    }

    /// The Desktop with the panel in it shows `display` now (or that display at another size): the panel goes there, in front.
    func follow(device id: ObjectIdentifier, transfer: UInt32, display: UInt32) {
        let key = Key.pick(id, transfer)
        following?.cancel()
        following = Task { @MainActor [weak self] in
            for _ in 0..<40 {
                guard !Task.isCancelled, let panel = self?.open[key], panel.isVisible else { return }
                if Self.place(panel, on: display) { panel.orderFrontRegardless(); return }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    /// The host closed device `id`'s pick: its panel goes, answering nothing (the device was told why).
    func close(device id: ObjectIdentifier, transfer: UInt32) { end(.pick(id, transfer)) }

    private func end(_ key: Key) {
        guard let panel = open.removeValue(forKey: key) else { return }
        DeviceKeyGuard.picks.remove(panel)
        panel.cancel(nil)
        giveBack(key)
    }

    /// The Mac goes back to the app that was in front as the panel came (PickPanel.givesBack), once the panel has gone.
    private func giveBack(_ key: Key) {
        guard let app = before.removeValue(forKey: key) else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                let others = self?.open.isEmpty == false
                    || NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSOpenPanel) }
                guard PickPanel.givesBack(sillActive: NSApp.isActive, otherWindows: others, before: app.processIdentifier, own: getpid(),
                                          runs: !app.isTerminated) else { return }
                NSApp.yieldActivation(to: app)
                app.activate(from: .current, options: [])
            }
        }
    }

    // MARK: In front

    /// Sill in front, and the panel with it when it is up already.
    private func bringForward(_ panel: NSOpenPanel?) {
        NSApp.activate()
        panel?.makeKeyAndOrderFront(nil)
    }

    /// Sill the active app though no click led to it, which macOS may refuse an app that asks for itself: by Accessibility, as
    /// the host activates a streamed window's app. On the main thread: for its own process that call sends nothing, it runs
    /// AppKit's code where it was made, which off the main thread can end Sill (2026-12-27, OwnApp).
    private static func activateSill() {
        guard AXIsProcessTrusted() else { return }
        let app = AXUIElementCreateApplication(getpid())
        AXUIElementSetMessagingTimeout(app, 1)
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    // MARK: The panel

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
