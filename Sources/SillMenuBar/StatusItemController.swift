import AppKit
import SwiftUI
import SillHostCore
import StreamProtocol

/// One line of the status menu, as data. `MenuBuilder` makes the list, the status item turns it
/// into NSMenuItems, and the previews hook prints it to menu.txt, so the three cannot disagree.
struct MenuEntry: Equatable {
    enum Kind: Equatable { case card, item, separator }
    enum Action: Equatable {
        case none
        case allowScreenRecording, allowAccessibility, openPrivacy
        /// These two are absolute, like the radio items: each sets what the item offered when the
        /// menu was built (on when it showed unchecked). A device can change the setting while the
        /// menu is open, which does not rebuild it, and a toggle would then do the opposite of what
        /// the item shows.
        case setVirtualDisplay(Bool)
        case setVirtualDesktop(Bool)
        case setDirectWireless(Bool)
        case setSendAudio(Bool)
        /// Stay Awake, which a device turned on: off.
        case endStayAwake
        case setMaxFPS(Int), setBitrate(Int), setCaptureScale(CGFloat)
        case toggleLaunchAtLogin
        case showLog, showSettings, quit
        /// Settings on one tab (Remote Access…); the plain `showSettings` stays for ⌘,. (Swift
        /// allows no second case named `showSettings`.)
        case showSettingsTab(SettingsTab)
        /// Pair iPhone or iPad…: a pairing window, or the open one brought forward.
        case showPairing
        /// "‹device› Wants to Pair": the window that shows its code brought forward, else one
        /// opened on the Mac, asked by that device.
        case showPairingRequest(name: String, showing: Bool)
        /// The question about a device on the USB cable, forward (CableAsk).
        case showCableQuestion
        /// Sill 0.4 Is Available…: the release's page on GitHub, in the browser (UpdateChecker).
        case openUpdate(URL)
        /// The answer to the hint that Direct Wireless Connection isn’t used (DirectUse): off, or kept on.
        case answerDirectHint(turnOff: Bool)
        /// Send Files to ‹device›…: the Open panel, its files to that device.
        case sendFiles(HostStatusSnapshot.FileTarget)
        /// Stop Transfer: that device's transfer one way stops (the device told).
        case stopFiles(ObjectIdentifier, toDevice: Bool)
        /// Show in Finder: the files from devices the card says were received.
        case revealFiles([URL])
    }

    var kind: Kind
    var title = ""
    var subtitle: String?
    var checked = false
    var enabled = true
    /// An orange warning in front: something needs the user.
    var attention = false
    /// ⌘ plus this key.
    var key = ""
    var action: Action = .none
    var children: [MenuEntry] = []

    static let separator = MenuEntry(kind: .separator)
}

/// Launch at login as the menu shows it.
struct LoginState: Equatable {
    var available: Bool
    var on: Bool
    var needsApproval: Bool
    var error: String?
}

/// The status menu, top to bottom. Titles are title case, subtitles sentence case. The controls
/// mirror the Settings window and only ever set the app's settings.
enum MenuBuilder {
    /// Update Now as the menu's update item needs it (AppUpdater.menu). `.none`: not in this build, and
    /// the item is what it was before Update Now.
    struct UpdateMenuState: Equatable {
        var phase: UpdateInstallPolicy.Phase = .idle
        var available = false
        var refusal: UpdateInstallPolicy.Refusal?
        /// This Sill is a nightly: its build, for the item's "You have nightly 0.6.2 (1597)".
        var runningBuild: Int?

        static let none = UpdateMenuState()
    }

    /// `update`: a newer release the update check found, and this Sill's version: one item right
    /// after the card and anything needing attention. The glyph never changes for it: the attention
    /// glyph means Sill needs the person before it can work, and an update needs nothing. With Update
    /// Now available (`install`) the item opens Settings › General, where its button is, and says how
    /// an update under way goes; otherwise it opens the release's page, as before.
    static func entries(presentation p: StatusPresentation, config: HostConfig, login: LoginState,
                        permissions: PermissionState,
                        update: (offer: UpdatePolicy.Offer, running: SillVersion)? = nil,
                        install: UpdateMenuState = .none, directHint: Bool = false) -> [MenuEntry] {
        var menu: [MenuEntry] = [MenuEntry(kind: .card, title: p.header)]
        for a in p.attention {
            let action: MenuEntry.Action = switch a.action {
            case .allowScreenRecording: .allowScreenRecording
            case .allowAccessibility: .allowAccessibility
            case .showRemoteAccess: .showSettingsTab(.remoteAccess)
            case .showDevices: .showSettingsTab(.devices)
            case .showGeneral: .showSettingsTab(.general)
            case .openSystemSettings(let page): .openUpdate(page)      // opened as any page is
            case .showStreaming: .showSettingsTab(.streaming)
            case .pairingRequest(let name, let showing): .showPairingRequest(name: name, showing: showing)
            case .cableQuestion: .showCableQuestion
            case .none: .none
            }
            menu.append(MenuEntry(kind: .item, title: a.title, subtitle: a.subtitle, enabled: action != .none,
                                  attention: true, action: action))
        }
        if let update {
            if install.available {
                let item = UpdateInstallPolicy.menuItem(install.phase, offered: update.offer.version, running: update.running,
                                                        available: true, refusal: install.refusal, offeredBuild: update.offer.build,
                                                        runningBuild: install.runningBuild)
                menu.append(MenuEntry(kind: .item, title: item.title, subtitle: item.subtitle,
                                      action: item.opensSettings ? .showSettingsTab(.general) : .openUpdate(update.offer.url)))
            } else {
                menu.append(MenuEntry(kind: .item, title: UpdatePolicy.menuTitle(update.offer),
                                      subtitle: UpdatePolicy.menuSubtitle(running: update.running), action: .openUpdate(update.offer.url)))
            }
        }
        // Direct Wireless Connection on for two weeks and never used (DirectUse): said until it is answered, once. Like an
        // update it needs nothing of the person, so no warning and no glyph.
        if directHint {
            menu.append(MenuEntry(kind: .item, title: DirectWirelessWords.hintTitle, subtitle: DirectWirelessWords.hintSubtitle, children: [
                MenuEntry(kind: .item, title: DirectWirelessWords.turnOff, action: .answerDirectHint(turnOff: true)),
                MenuEntry(kind: .item, title: DirectWirelessWords.keepOn, action: .answerDirectHint(turnOff: false)),
            ]))
        }
        menu.append(.separator)

        // Files (docs/files-plan.md §7.5, FilesMenu): Stop Transfer for each transfer running and Show in Finder for
        // files received, under the card that shows them; then Send Files to ‹device›…, one item for one device, a
        // submenu for two or more, each opening the Open panel; none while Share files with devices is off or no
        // device takes files.
        var filesGroup: [MenuEntry] = p.fileStops.map { MenuEntry(kind: .item, title: $0.title, action: .stopFiles($0.id, toDevice: $0.toDevice)) }
        if !p.fileReveal.isEmpty {
            filesGroup.append(MenuEntry(kind: .item, title: FilesMenu.showInFinder, action: .revealFiles(p.fileReveal)))
        }
        let send = { (c: FilesMenu.Choice) -> MenuEntry in
            MenuEntry(kind: .item, title: c.title, action: .sendFiles(p.fileTargets[c.index]))
        }
        switch FilesMenu.item(names: p.fileTargets.map(\.name)) {
        case .none: break
        case .one(let choice): filesGroup.append(send(choice))
        case .several(let title, let items): filesGroup.append(MenuEntry(kind: .item, title: title, children: items.map(send)))
        }
        if !filesGroup.isEmpty {
            menu += filesGroup
            menu.append(.separator)
        }

        // Stay Awake, only while a device's key keeps this Mac awake (MacKeyHub): what does it, and the way to end it here.
        if let device = p.stayAwake {
            menu.append(MenuEntry(kind: .item, title: MacKeyWords.stayAwake, subtitle: MacKeyWords.stayAwakeNote(device), checked: true,
                                  action: .endStayAwake))
            menu.append(.separator)
        }

        menu.append(MenuEntry(kind: .item, title: String(localized: "Virtual Display"), subtitle: p.virtualDisplayNote,
                              checked: config.virtualDisplay, action: .setVirtualDisplay(!config.virtualDisplay)))
        // The Virtual Desktop (phase 2b): a desktop of Sill's own after this Mac's screens, its subtitle what it is doing.
        menu.append(MenuEntry(kind: .item, title: VirtualDesktopWords.menuItem, subtitle: p.virtualDesktopNote,
                              checked: config.virtualDesktop, action: .setVirtualDesktop(!config.virtualDesktop)))
        menu.append(MenuEntry(kind: .item, title: String(localized: "Frame Rate"), children: SettingsChoices.maxFPS.map { fps in
            MenuEntry(kind: .item, title: String(localized: "Up to \(fps) fps"), checked: config.maxFPS == fps, action: .setMaxFPS(fps))
        }))
        var quality = QualityPreset.allCases.map { preset in
            MenuEntry(kind: .item, title: preset.title, checked: config.bitrate == preset.rawValue, action: .setBitrate(preset.rawValue))
        }
        if QualityPreset(rawValue: config.bitrate) == nil {
            quality.append(MenuEntry(kind: .item, title: QualityPreset.title(forBitrate: config.bitrate), checked: true, enabled: false))
        }
        // The home quality, as ever; while every connected device is away, the subtitle says which
        // quality runs instead (the away one is set in Settings › Streaming, never here).
        let qualityNote = p.away
            ? String(localized: "Away from home now: \(QualityPreset.shortTitle(bitrate: config.awayBitrate, captureScale: Double(config.awayCaptureScale)))")
            : String(localized: "Per 60 fps; a 120 fps stream gets twice as much")
        menu.append(MenuEntry(kind: .item, title: String(localized: "Quality"), subtitle: qualityNote, children: quality))
        // Standard is one pixel a point: a quarter of a Retina display's pixels, and on a 1x display
        // the same capture as Retina (CaptureScale holds the knob to the display's own scale).
        menu.append(MenuEntry(kind: .item, title: String(localized: "Resolution"), children: [
            MenuEntry(kind: .item, title: String(localized: "Retina"), checked: config.captureScale >= 1.5, action: .setCaptureScale(2)),
            MenuEntry(kind: .item, title: String(localized: "Standard"), subtitle: String(localized: "On a Retina display, a quarter of the pixels to encode"),
                      checked: config.captureScale < 1.5, action: .setCaptureScale(1)),
        ]))
        // The last of what streams: the sound of it (docs/audio-plan.md §6), a beta, which its title
        // says (in the title, so menu.txt and VoiceOver have it too). Absolute, like Virtual Display:
        // it sets the value it showed.
        menu.append(MenuEntry(kind: .item, title: String(localized: "Send Audio (Beta)"), subtitle: String(localized: "The Mac keeps playing it too"),
                              checked: config.sendAudio, action: .setSendAudio(!config.sendAudio)))
        menu.append(.separator)

        // How Sill runs on this Mac, not the picture: devices reach it over peer-to-peer Wi-Fi too.
        // Here as well as in Settings because it is situational (on in a café, off at home).
        menu.append(MenuEntry(kind: .item, title: String(localized: "Direct Wireless Connection"),
                              subtitle: p.directWirelessNote,
                              checked: config.directWireless, action: .setDirectWireless(!config.directWireless)))
        // Opens the pane rather than toggling: turning it on is worth reading what it does, and the
        // internet switch stays one deliberate step deeper, never in the menu.
        if let note = p.remoteAccessNote {
            menu.append(MenuEntry(kind: .item, title: String(localized: "Remote Access…"), subtitle: note, action: .showSettingsTab(.remoteAccess)))
        }
        var loginNote: String?
        if !login.available { loginNote = String(localized: "Available when Sill runs from its app bundle") }
        else if let error = login.error { loginNote = error }
        else if login.needsApproval { loginNote = String(localized: "Approve Sill in System Settings › Login Items") }
        menu.append(MenuEntry(kind: .item, title: String(localized: "Launch at Login"), subtitle: loginNote, checked: login.on,
                              enabled: login.available, action: .toggleLaunchAtLogin))
        menu.append(MenuEntry(kind: .item, title: String(localized: "Permissions"), children: [
            permissions.screenRecording
                ? MenuEntry(kind: .item, title: String(localized: "Screen Recording: Allowed"), enabled: false)
                : MenuEntry(kind: .item, title: String(localized: "Screen Recording: Not Allowed…"), action: .allowScreenRecording),
            permissions.accessibility
                ? MenuEntry(kind: .item, title: String(localized: "Accessibility: Allowed"), enabled: false)
                : MenuEntry(kind: .item, title: String(localized: "Accessibility: Not Allowed…"), action: .allowAccessibility),
            .separator,
            MenuEntry(kind: .item, title: String(localized: "Open Privacy & Security…"), action: .openPrivacy),
        ]))
        menu.append(.separator)

        if p.remoteAccessNote != nil {
            menu.append(MenuEntry(kind: .item, title: String(localized: "Pair iPhone or iPad…"), enabled: p.canPair, action: .showPairing))
        }
        menu.append(MenuEntry(kind: .item, title: String(localized: "Show Log…"), action: .showLog))
        menu.append(MenuEntry(kind: .item, title: String(localized: "Settings…"), key: ",", action: .showSettings))
        menu.append(.separator)
        menu.append(MenuEntry(kind: .item, title: String(localized: "Quit Sill"), key: "q", action: .quit))
        return menu
    }

    /// The live menu for `model` as it would open now (the status item's rebuild, and
    /// -SillPrintMenuAfter): its presentation, settings, login item, permissions and any update the
    /// check found.
    @MainActor
    static func entries(for model: AppModel) -> [MenuEntry] {
        let login = LoginState(available: model.loginItem.available, on: model.loginItem.isOn,
                               needsApproval: model.loginItem.needsApproval, error: model.loginItem.error)
        let permissions = PermissionState(screenRecording: model.permissions.screenRecording,
                                          accessibility: model.permissions.accessibility)
        // Update Now's own choice where it has one (a nightly), else the check's.
        let update = (model.updater.offered ?? model.updates.offer).flatMap { offer in model.updates.runningVersion.map { (offer: offer, running: $0) } }
        if update != nil { model.updater.refresh() }
        return entries(presentation: model.presentation, config: model.settings.config, login: login, permissions: permissions,
                       update: update, install: model.updater.menu, directHint: model.settings.directHintDue)
    }

    /// The menu as text, for the previews: "✓" checked, "⚠" attention, "(off)" disabled.
    static func dump(_ entries: [MenuEntry], card: StatusPresentation? = nil, indent: String = "") -> String {
        var out = ""
        for e in entries {
            switch e.kind {
            case .separator:
                out += indent + "────────\n"
            case .card:
                guard let p = card else { out += indent + "[card]\n"; continue }
                out += indent + "[card] \(p.header)\n"
                if let s = p.subtitle { out += indent + "       \(s)\n" }
                for row in [p.source].compactMap({ $0 }) + p.devices + p.files {
                    out += indent + "       · \(row.title)\(row.detail.map { " — \($0)" } ?? "")\n"
                }
            case .item:
                let mark = e.attention ? "⚠ " : (e.checked ? "✓ " : "  ")
                var line = indent + mark + e.title
                if !e.key.isEmpty { line += "  ⌘" + e.key.uppercased() }
                if !e.enabled { line += "  (off)" }
                if let s = e.subtitle { line += "  — \(s)" }
                out += line + (e.children.isEmpty ? "\n" : " ▸\n")
                if !e.children.isEmpty { out += dump(e.children, indent: indent + "    ") }
            }
        }
        return out
    }
}

/// The menu bar item and its menu. The menu is rebuilt each time it opens (permissions and the
/// login item re-read first), and the status card inside it follows the host live while it is
/// open. Every control only sets `model.settings.config`, the one path to the coordinator.
///
/// Its actions are AppKit target/action, the one safe place to start what may run a modal loop
/// (NSApp.terminate): see AppDelegate.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    private let menu = NSMenu()
    private let model: AppModel
    private let card: NSHostingView<LiveStatusCard>
    private var glyph: (state: StatusGlyph.State, icon: MenuBarIcon)?
    private var menuOpen = false
    /// Files dragged onto the icon (FilesMenu.drop): a clear view over the button that takes drags, never clicks.
    private let drop = IconDrop()
    /// A drop with several devices to choose from: its files until the choice menu, opened from a run-loop Timer
    /// (the modal-loop rule), is answered.
    private var dropped: [URL] = []

    private static let attentionImage: NSImage? = {
        let config = NSImage.SymbolConfiguration(paletteColors: [.systemOrange])
        let image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: String(localized: "Needs attention"))?
            .withSymbolConfiguration(config)
        image?.isTemplate = false
        return image
    }()

    init(model: AppModel) {
        self.model = model
        card = NSHostingView(rootView: LiveStatusCard(model: model))
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        item.autosaveName = "SillStatusItem"
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        if let button = item.button {
            drop.frame = button.bounds
            drop.autoresizingMask = [.width, .height]
            button.addSubview(drop)
        }
        drop.decide = { [weak self] urls in self?.dropAnswer(urls) ?? .refused }
        drop.take = { [weak self] urls, answer in self?.take(urls, answer) }
        // Another drawing (issue #495): a device's app icon, the switch, a choice in Settings.
        model.settings.onMenuBarIconChange = { [weak self] in self?.show(model.presentation) }
        show(model.presentation)
    }

    // MARK: Files dropped on the icon

    /// What a drop of these files does now: refused unless Share files with devices is on, the Mac unlocked and a
    /// paired device that takes files connected (the menu's targets), and every item one Sill sends.
    private func dropAnswer(_ urls: [URL]) -> FilesMenu.Drop {
        FilesMenu.drop(targets: model.presentation.fileTargets.count, items: urls.map(FileItems.kind))
    }

    private func take(_ urls: [URL], _ answer: FilesMenu.Drop) {
        let targets = model.presentation.fileTargets
        switch answer {
        case .refused: break
        case .send(let index):
            guard targets.indices.contains(index) else { return }
            model.coordinator?.sendFiles(urls, to: targets[index])
        case .choose:
            dropped = urls
            // Never popUp from the drag's own callback: a Timer on the run loop opens it (the modal-loop rule).
            let timer = Timer(timeInterval: 0, target: self, selector: #selector(showDropChoices), userInfo: nil, repeats: false)
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    /// The devices to send the dropped files to, at the icon.
    @objc private func showDropChoices() {
        guard let button = item.button, !dropped.isEmpty else { return }
        let targets = model.presentation.fileTargets
        let choices = NSMenu(title: FilesMenu.dropTitle)
        choices.autoenablesItems = false
        let header = NSMenuItem(title: FilesMenu.dropTitle, action: nil, keyEquivalent: "")
        header.isEnabled = false
        choices.addItem(header)
        for c in FilesMenu.dropChoices(names: targets.map(\.name)) {
            let item = NSMenuItem(title: c.title, action: #selector(dropChosen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = DropChoice(device: targets[c.index], urls: dropped)
            choices.addItem(item)
        }
        dropped = []
        choices.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    private final class DropChoice {
        let device: HostStatusSnapshot.FileTarget
        let urls: [URL]
        init(device: HostStatusSnapshot.FileTarget, urls: [URL]) { self.device = device; self.urls = urls }
    }

    @objc private func dropChosen(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? DropChoice else { return }
        model.coordinator?.sendFiles(choice.urls, to: choice.device)
    }

    /// The glyph, tooltip and accessibility label for a new presentation.
    func show(_ p: StatusPresentation) {
        guard let button = item.button else { return }
        let icon = model.settings.menuBarIcon
        if glyph?.state != p.glyph || glyph?.icon != icon {
            // One line per change of drawing, and none for the original a launch starts with.
            if glyph?.icon != icon, glyph != nil || icon != .standard {
                print(MenuBarIcon.Copy.line(icon, follows: model.settings.menuBarIconFollows,
                                            said: model.settings.deviceIcons.latest?.icon, from: model.menuBarIconDevice))
            }
            glyph = (p.glyph, icon)
            button.image = StatusGlyph.image(p.glyph, icon: icon)
        }
        button.toolTip = p.tooltip
        button.setAccessibilityLabel(p.accessibilityLabel)
        // A device joining while the menu is open makes the card taller.
        if menuOpen { card.frame.size = card.fittingSize }
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        model.permissions.refresh()
        model.loginItem.refresh()
        // The macOS firewall asked again (FirewallCheck: read-only, a few ms, off the main thread), so
        // a block that came after launch (a Deny in the firewall's own prompt, Block all incoming
        // connections turned on) is told where the user looks when devices can't connect: the glyph at
        // once, Devices Can’t Connect from the menu's next opening (it is built before the answer).
        model.coordinator?.checkFirewall()
        rebuild()
    }

    func menuWillOpen(_ menu: NSMenu) { menuOpen = true }
    func menuDidClose(_ menu: NSMenu) { menuOpen = false }

    private func rebuild() {
        menu.removeAllItems()
        for entry in MenuBuilder.entries(for: model) {
            menu.addItem(makeItem(entry))
        }
    }

    private func makeItem(_ e: MenuEntry) -> NSMenuItem {
        switch e.kind {
        case .separator:
            return .separator()
        case .card:
            let cardItem = NSMenuItem()
            card.frame = NSRect(origin: .zero, size: card.fittingSize)
            cardItem.view = card
            return cardItem
        case .item:
            let menuItem = NSMenuItem(title: e.title, action: e.action == .none ? nil : #selector(menuAction(_:)), keyEquivalent: e.key)
            menuItem.target = self
            menuItem.representedObject = e.action
            menuItem.state = e.checked ? NSControl.StateValue.on : .off
            menuItem.isEnabled = e.enabled
            if let subtitle = e.subtitle {
                if #available(macOS 14.4, *) { menuItem.subtitle = subtitle } else { menuItem.toolTip = subtitle }
            }
            if e.attention { menuItem.image = Self.attentionImage }
            if !e.children.isEmpty {
                let submenu = NSMenu(title: e.title)
                submenu.autoenablesItems = false
                for child in e.children { submenu.addItem(makeItem(child)) }
                menuItem.submenu = submenu
            }
            return menuItem
        }
    }

    @objc private func menuAction(_ sender: NSMenuItem) {
        guard let action = sender.representedObject as? MenuEntry.Action else { return }
        switch action {
        case .none: break
        case .allowScreenRecording: model.permissions.requestScreenRecording()
        case .allowAccessibility: model.permissions.requestAccessibility()
        case .openPrivacy: model.permissions.openPrivacyPane()
        case .setVirtualDisplay(let on): model.settings.config.virtualDisplay = on
        case .setVirtualDesktop(let on): model.settings.config.virtualDesktop = on
        case .setDirectWireless(let on): model.settings.config.directWireless = on
        case .setSendAudio(let on): model.settings.config.sendAudio = on
        case .endStayAwake: model.coordinator?.endStayAwake()
        case .setMaxFPS(let fps): model.settings.config.maxFPS = fps
        case .setBitrate(let bitrate): model.settings.config.bitrate = bitrate
        case .setCaptureScale(let scale): model.settings.config.captureScale = scale
        case .toggleLaunchAtLogin: model.loginItem.set(!model.loginItem.isOn)
        case .showLog: model.showLog?()
        case .showSettings: model.showSettings?(nil)
        case .showSettingsTab(let tab): model.showSettings?(tab)
        case .showPairing: model.pairDevice()
        case .showPairingRequest(let name, let showing): model.showPairingRequest(name: name, showing: showing)
        case .showCableQuestion: model.bringCableQuestionForward?()
        case .openUpdate(let url): NSWorkspace.shared.open(url)   // the browser; no modal loop
        case .answerDirectHint(let turnOff): model.settings.answerDirectHint(turnOff: turnOff)
        case .sendFiles(let target): model.sendFiles(to: target)   // the Open panel's `begin`
        case .stopFiles(let id, let toDevice): model.coordinator?.stopFiles(device: id, toDevice: toDevice)
        case .revealFiles(let urls): NSWorkspace.shared.activateFileViewerSelecting(urls)
        case .quit: NSApp.terminate(nil)
        }
    }
}

/// A clear view over Sill's menu bar icon that takes files dragged onto it (docs/files-plan.md §7.5): the drag shows
/// a copy where `decide` takes them and is refused otherwise (macOS slides the files back); a drop hands them to `take`.
/// It never takes a click (its hit test passes them to the button under it); AppKit finds a drag's destination by the
/// types a view registered, not by that hit test.
@MainActor
final class IconDrop: NSView {
    var decide: (([URL]) -> FilesMenu.Drop)?
    var take: (([URL], FilesMenu.Drop) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func urls(_ info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    /// One drag's answer, worked out once (it is asked at every move over the icon).
    private var last: (drag: Int, answer: FilesMenu.Drop)?

    private func answer(_ info: NSDraggingInfo) -> FilesMenu.Drop {
        if let last, last.drag == info.draggingSequenceNumber { return last.answer }
        let a = decide?(urls(info)) ?? .refused
        last = (info.draggingSequenceNumber, a)
        return a
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { answer(sender) == .refused ? [] : .copy }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { answer(sender) == .refused ? [] : .copy }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { answer(sender) != .refused }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = urls(sender)
        let a = decide?(files) ?? .refused
        guard a != .refused else { return false }
        take?(files, a)
        return true
    }
}
