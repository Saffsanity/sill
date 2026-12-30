import AppKit
import CameraFeed
import Combine
import SwiftUI
import SillHostCore
import StreamProtocol

/// One Settings tab: a grouped Form, 520 pt wide. The controls bind straight to
/// `settings.config`, whose didSet is the one path to the host (see HostSettings).
struct SettingsPane: View {
    let tab: SettingsTab
    let model: AppModel
    /// The previews (DebugHooks): General's update section in this state instead of the live one,
    /// so a render does not depend on what an earlier run stored.
    var previewUpdates: UpdatePolicy.Pane?
    /// …and its clipboard section with macOS's answer as given, never read from this Mac.
    var previewClipboardAccess: ClipboardPolicy.MacAccess?
    /// …and what the macOS firewall does as given (FirewallRule), never asked.
    var previewFirewall: FirewallRule.Verdict?
    /// …and the language General's row says: the bare binary the previews come from has none, so no row.
    var previewLanguage: String?
    /// …and Virtual Display's with this host status (Sill's display for a Mac with no screen, the guard for #380).
    var previewStatus: HostStatusSnapshot?

    var body: some View {
        Group {
            switch tab {
            case .general: GeneralPane(model: model, settings: model.settings, previewUpdates: previewUpdates,
                                       previewClipboardAccess: previewClipboardAccess, previewFirewall: previewFirewall,
                                       previewLanguage: previewLanguage)
            case .devices: LiveDevicesPane(model: model, settings: model.settings)
            case .streaming: StreamingPane(model: model, settings: model.settings)
            case .virtualDisplay: VirtualDisplayPane(model: model, settings: model.settings, previewStatus: previewStatus)
            case .permissions: PermissionsPane(model: model)
            case .remoteAccess: LiveRemoteAccessPane(model: model, settings: model.settings)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        // Permissions and the login item change behind Sill's back, in System Settings. Re-read
        // them once a second, only while this tab is on screen, and when Sill becomes active; an
        // idle Sill with Settings closed wakes for nothing. The Devices and Remote Access panes
        // follow the host's status, which is pushed, so they poll nothing.
        .task(id: model.visibleSettingsTab == tab) {
            // General on screen: whether the macOS firewall blocks Sill, asked again (FirewallCheck).
            if model.visibleSettingsTab == tab, tab == .general { model.coordinator?.checkFirewall() }
            guard model.visibleSettingsTab == tab, tab != .streaming, tab != .devices, tab != .remoteAccess else { return }
            while !Task.isCancelled {
                model.permissions.refresh()
                model.loginItem.refresh()
                // Where Sill runs, for Update Now (nothing unless a release is offered and it is available).
                if tab == .general { model.updater.refresh() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.permissions.refresh()
            model.loginItem.refresh()
            if tab == .general { model.updater.refresh() }
            // Back from Terminal with the command run: General's firewall line follows.
            if model.visibleSettingsTab == tab, tab == .general { model.coordinator?.checkFirewall() }
        }
    }
}

/// Footer text the way System Settings sets it: small, secondary, from the leading edge.
struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An orange problem line with its sign.
struct Warning: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A system error message inside a sentence of ours: without its own full stop.
func withoutFullStop(_ text: String) -> String {
    text.hasSuffix(".") ? String(text.dropLast()) : text
}

// MARK: General

private struct GeneralPane: View {
    let model: AppModel
    @Bindable var settings: HostSettings
    var previewUpdates: UpdatePolicy.Pane?
    var previewClipboardAccess: ClipboardPolicy.MacAccess?
    var previewFirewall: FirewallRule.Verdict?
    var previewLanguage: String?

    private static let runsFromApplications = Bundle.main.bundlePath.hasPrefix("/Applications/")
    /// Sponsors and Contributors' sheet (ThanksView).
    @State private var thanksShown = false

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(get: { model.loginItem.isOn }, set: { model.loginItem.set($0) }))
                    .disabled(!model.loginItem.available)
                if !model.loginItem.available {
                    Footnote(String(localized: "Available when Sill runs from its app bundle."))
                } else if model.loginItem.needsApproval {
                    LabeledContent("Waiting for your approval") {
                        Button("Approve in System Settings…") { model.loginItem.openSystemSettings() }
                    }
                }
                if let error = model.loginItem.error {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
            }
            // How Sill shows on this Mac, beside whether it starts with it (issue #495): at once, no restart.
            MenuBarIconSection(follows: $settings.menuBarIconFollows, chosen: $settings.menuBarIconChosen,
                               shown: settings.menuBarIcon, said: settings.deviceIcons.latest?.icon, device: model.menuBarIconDevice)
            // The language Sill is in, only while it has more than one; macOS keeps the choice.
            if let language = previewLanguage ?? AppLanguage.ofThisApp { LanguageSection(language: language) }
            Section {
                LabeledContent("Running from") {
                    Text(Bundle.main.bundlePath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                if !Self.runsFromApplications {
                    Label("The login item and the permissions follow this copy of Sill. Keep one copy, in Applications.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            Section {
                // This Mac's name for Sill (docs/names-plan.md): empty is the computer name. Saved on Return or on
                // leaving the field, never each keystroke, so devices and the network see one rename.
                MacNameField(name: $settings.macName, computer: StreamCoordinator.computerName)
                LabeledContent("Visible on your network as") { Text(networkName) }
                if let clash = MacNameWords.clash(wanted: model.coordinator?.macName ?? StreamCoordinator.computerName,
                                                  registered: registeredName) {
                    Text(clash).font(.callout).foregroundStyle(.orange)
                }
            } footer: {
                // The footnote from the leading edge, then the link to the computer name under it (one line beside
                // it wrapped and centred the footnote).
                VStack(alignment: .leading, spacing: 4) {
                    Footnote(MacNameWords.footnote(computer: StreamCoordinator.computerName))
                    Button("Change It in Sharing Settings…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Sharing-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.link)
                    .font(.footnote)
                }
            }
            // Beside the name devices see: the macOS firewall keeping them out (FirewallRule), only
            // while it does.
            if let firewall = previewFirewall ?? model.coordinator?.status.snapshot.firewall, firewall.blocksDevices {
                FirewallSection(verdict: firewall)
            }
            // How devices reach this Mac, so beside its name on the network. Applies at once without
            // restarting the stream (the listener is replaced); enabled in test pattern mode too,
            // where it is saved and changes only the listener.
            DirectWirelessSection(on: $settings.config.directWireless, hint: settings.directHintDue,
                                  answer: { settings.answerDirectHint(turnOff: $0) })
            // The clipboard both ways (HostClipboard): at once, no restart. Each device has its own
            // switch too. macOS's answer is read with the permissions (once a second while this pane
            // shows, and when Sill becomes active), never in a preview.
            ClipboardSection(shareClipboard: $settings.config.shareClipboard,
                             images: $settings.config.shareClipboardImages,
                             access: previewClipboardAccess ?? model.permissions.clipboardAccess,
                             allow: { model.permissions.allowClipboard() })
            // Files from devices (FileHub, docs/files-plan.md §9): at once, no restart; off stops every transfer.
            FilesSection(shareFiles: $settings.config.shareFiles, folderPath: $settings.config.filesFolder,
                         removableVolumes: model.permissions.removableVolumes)
            // The Sill Folder (FolderSync, docs/files-sync-plan.md): at once, no restart; off unless turned on.
            SyncFolderSection(syncFolder: $settings.config.syncFolder)
            if let preview = previewUpdates {
                UpdatesSection(pane: preview, automatic: .constant(true))
            } else {
                UpdatesSection(pane: model.updates.pane, install: model.updater.pane, installAvailable: model.updater.available,
                               automatic: $settings.updateCheck, autoSwitch: model.updater.automaticSwitch,
                               autoUpdate: Binding(get: { model.updater.memory.on }, set: { model.updater.setAutomaticUpdate($0) }),
                               nightlySwitch: model.updater.nightlySwitch,
                               nightly: Binding(get: { model.updater.memory.nightly }, set: { model.updater.setNightly($0) }),
                               actions: UpdatesSection.Actions(checkNow: { model.updates.checkNow() },
                                                               openRelease: { NSWorkspace.shared.open($0) },
                                                               updateNow: { model.updater.updateNow() },
                                                               confirm: { model.updater.confirm() },
                                                               cancel: { model.updater.cancelUpdate() }))
            }
            Section {
                HStack {
                    Button("Show Log…") { model.showLog?() }
                    Button("Reveal Log File") {
                        if let url = HostLog.shared.fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    }
                    .disabled(HostLog.shared.fileURL == nil)
                }
            }
            // Sponsors and Contributors (issue #154): the thank-you page, its list built in (Thanks, ThanksView).
            Section {
                Button(Thanks.Copy.rowTitle + "…") { thanksShown = true }
            } footer: {
                Footnote(Thanks.Copy.rowFootnote)
            }
            Section {
                // A way out when the status item is hidden (a crowded menu bar, the notch).
                Button("Quit Sill") { NSApp.terminate(nil) }
            } footer: {
                Footnote(String(localized: "Sill \(AppModel.version) (\(AppModel.build)). Free and open source."))
            }
        }
        .sheet(isPresented: $thanksShown) {
            ThanksView(done: { thanksShown = false })
                .frame(width: 520, height: 600)
        }
    }

    /// The name the network registered, while it advertises.
    private var registeredName: String? {
        if case .advertising(let name) = (model.coordinator?.status.snapshot ?? HostStatusSnapshot()).network { return name }
        return nil
    }

    private var networkName: String {
        let snapshot = model.coordinator?.status.snapshot ?? HostStatusSnapshot()
        switch snapshot.network {
        case .advertising(let name): return String(localized: "“\(name)”")
        case .notAdvertised: return String(localized: "Not advertised (test pattern mode)")
        case .failed: return String(localized: "Not visible (the listener failed)")
        case .waiting: return String(localized: "Not yet (waiting for the network)")
        case .starting, .registering: return String(localized: "Registering…")
        }
    }
}

// MARK: Language

/// Settings › General's Language (AppLanguage; Noah, 2026-12-25): the language Sill is in, in its own name, and the way to
/// macOS's own choice of it: Language & Region has no link to its list of apps, so the footnote says where that is.
struct LanguageSection: View {
    let language: String

    var body: some View {
        Section {
            LabeledContent(AppLanguage.title) { Text(language) }
        } footer: {
            // As the Mac's name has its link, under the footnote.
            VStack(alignment: .leading, spacing: 4) {
                Footnote(String(localized: "macOS keeps this under Applications in Language & Region: click +, then choose Sill and a language. Sill changes the next time it opens."))
                Button("Change It in Language & Region…") {
                    if let url = URL(string: AppLanguage.macSettings) { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(.link)
                .font(.footnote)
            }
        }
    }
}

// MARK: The Mac's name

/// Settings › General's Name: this Mac's name for Sill, the computer name as its placeholder. Return or leaving the
/// field saves it (HostSettings.macName); Esc puts back what is saved.
private struct MacNameField: View {
    @Binding var name: String
    let computer: String
    @State private var draft: String?
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: Binding(get: { draft ?? name }, set: { draft = $0 }), prompt: Text(computer))
            .focused($focused)
            .onSubmit(commit)
            .onExitCommand { draft = nil }
            .onChange(of: focused) { _, now in if !now { commit() } }
    }

    private func commit() {
        guard let d = draft else { return }
        draft = nil
        name = NameRules.macName(d)
    }
}

// MARK: Direct Wireless Connection

/// The switch, what it does and costs under it (it rests while a device is connected another way, DirectRest), and, once it
/// has been on for two weeks with no device connected directly, the hint with its two answers (DirectUse). Drawn alone in the
/// previews with and without the hint.
struct DirectWirelessSection: View {
    @Binding var on: Bool
    let hint: Bool
    let answer: (_ turnOff: Bool) -> Void

    var body: some View {
        Section {
            Toggle("Direct wireless connection", isOn: $on)
            if hint {
                Text(DirectWirelessWords.hint)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(DirectWirelessWords.turnOff) { answer(true) }
                    Button(DirectWirelessWords.keepOn) { answer(false) }
                }
            }
        } footer: {
            Footnote(DirectWirelessWords.footnote)
        }
    }
}

// MARK: Firewall

/// The macOS firewall keeps devices out (FirewallRule; a user's report of 2026-10-29), in the
/// Permissions pane's style: what it blocks and why that matters, then the Terminal command that
/// unblocks Sill, the running executable's path in it, with Copy; or, for Block all incoming
/// connections, where to turn it off. Nothing while the firewall lets devices in. Sill never runs the
/// command itself (it needs an administrator). Drawn alone in the previews in each verdict.
struct FirewallSection: View {
    let verdict: FirewallRule.Verdict
    @State private var copied = false

    var body: some View {
        if let line = FirewallRule.Copy.paneLine(verdict) {
            let command = FirewallRule.Copy.command(verdict)
            Section {
                LabeledContent {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        if let command {
                            Button(copied ? String(localized: "Copied") : String(localized: "Copy")) { copy(command) }
                                .help("Copies the command, to paste into Terminal")
                        }
                    }
                } label: {
                    Text("Firewall")
                    Text(line)
                }
                if let lines = FirewallRule.Copy.commandLines(verdict) {
                    // A line for the tool and one for each option, never "--" over "unblockapp".
                    Text(verbatim: lines.joined(separator: "\n"))
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(command ?? "")
                }
            }
        }
    }

    /// The command onto the clipboard, and "Copied" on the button for 2 s (VoiceOver hears it).
    private func copy(_ command: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        copied = true
        AccessibilityNotification.Announcement(String(localized: "Copied")).post()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}

// MARK: Clipboard

/// Share clipboard with devices (HostClipboard, docs/clipboard-plan.md): the switch and its footnote,
/// Include images under it (`HostConfig.shareClipboardImages`, the Mac owner's say on images: indented,
/// with its words, dimmed while the switch above is off), and while the switch is on and macOS does not
/// allow every read Sill makes on its own (ClipboardPolicy.MacAccess), why what is copied here stays on
/// this Mac and the way to allow it. Drawn alone in the previews in each of macOS's answers (DebugHooks).
struct ClipboardSection: View {
    @Binding var shareClipboard: Bool
    @Binding var images: Bool
    let access: ClipboardPolicy.MacAccess
    var allow: () -> Void = {}

    var body: some View {
        Section {
            Toggle("Share clipboard with devices", isOn: $shareClipboard)
            // The form draws the second line as the switch's description, under its title.
            Toggle(isOn: $images) {
                Text(ClipboardPolicy.Copy.macImagesTitle)
                Text(ClipboardPolicy.Copy.macImagesFootnote)
            }
            .padding(.leading, 18)
            .disabled(!shareClipboard)
            if shareClipboard, let warning = ClipboardPolicy.Copy.macAccessWarning(access) {
                VStack(alignment: .leading, spacing: 6) {
                    Warning(warning)
                    if let hint = ClipboardPolicy.Copy.macAccessHint(access) {
                        Text(hint)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(ClipboardPolicy.Copy.macAccessButton, action: allow)
                }
            }
        } footer: {
            Footnote(ClipboardPolicy.Copy.macFootnote)
        }
    }
}

// MARK: Files

/// Share files with devices (FileHub, docs/files-plan.md §9): the switch, where files from devices are kept
/// (Downloads › Sill unless another folder is chosen), Show in Finder, Other Folder… and, with another folder,
/// the way back to Downloads › Sill, and the footnote. Sill never opens or reveals a file by itself; Show in
/// Finder is the Mac's person's own click. The Open panel is `begin`, never `runModal` (the modal-loop rule),
/// and a folder that is a link or that Sill cannot write is refused here, its reason inline (never an alert).
struct FilesSection: View {
    @Binding var shareFiles: Bool
    /// `HostConfig.filesFolder`: a folder's path, nil for Downloads › Sill.
    @Binding var folderPath: String?
    /// Removable Volumes as last read (PermissionsModel): while it is refused, a folder on another disk says so.
    var removableVolumes = RemovableVolumesPermission.Access.allowed
    @State private var refusal: String?

    private var folder: URL { folderPath.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileStore.defaultDestination }

    var body: some View {
        Section {
            Toggle("Share files with devices", isOn: $shareFiles)
            LabeledContent("Save files from devices in") {
                Text(folderPath == nil ? FilesCopy.defaultPlace : folder.lastPathComponent)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            HStack(spacing: 8) {
                Button("Show in Finder") {
                    try? FileStore(destination: folder).prepare()
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                }
                Button("Other Folder…") { chooseFolder() }
                if folderPath != nil {
                    Button("Use \(FilesCopy.defaultPlace)") { folderPath = nil; refusal = nil }
                }
            }
            if let refusal { Warning(refusal) }
            if let refused = RemovableVolumesPermission.filesWarning(folderPath: folderPath, access: removableVolumes) {
                Warning(refused)
            }
        } footer: {
            Footnote(String(localized: "A paired iPhone or iPad can send files to this Mac and get files you choose. Files from devices are marked as downloaded, so macOS checks them before they open. Never while this Mac is locked."))
        }
    }

    /// The Mac's person picks the folder: their choice is what lets Sill write there.
    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = false
        panel.prompt = String(localized: "Choose")
        panel.message = String(localized: "Choose where Sill saves files from your iPhone and iPad.")
        panel.directoryURL = folder.deletingLastPathComponent()
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            if let why = FileStore.refusal(forFolder: url) { refusal = why; return }
            refusal = nil
            folderPath = url.standardizedFileURL == FileStore.defaultDestination.standardizedFileURL ? nil : url.path
        }
    }
}

/// Sync the Sill Folder with Devices (FolderSync, docs/files-sync-plan.md §3): the switch, Show in Finder (which
/// makes ~/Sill Folder if it is missing: in the home folder, so macOS asks nothing) and the footnote. Off unless
/// turned on; each device has its own switch too.
struct SyncFolderSection: View {
    @Binding var syncFolder: Bool

    var body: some View {
        Section {
            Toggle(SyncCopy.macSwitch, isOn: $syncFolder)
            HStack(spacing: 8) {
                Button("Show in Finder") {
                    let folder = FolderSync.Places.standard.folder
                    try? SyncDisk(folder: folder).prepare()
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                }
            }
        } footer: {
            Footnote(SyncCopy.macFootnote)
        }
    }
}

// MARK: Updates

/// Settings › General's update check: the automatic switch, the line (what the last check found, or
/// why Sill cannot check), Open Release Page… while a newer release is offered, and Check Now. With
/// Update Now in this build (`installAvailable`), its button beside them, its progress, its question
/// before a disconnect, and why it cannot run here (docs/one-click-update-plan.md §4.7). Plain values
/// in, so the previews draw every state. Errors show here and in the log, never in an alert.
struct UpdatesSection: View {
    struct Actions {
        var checkNow: () -> Void = {}
        var openRelease: (URL) -> Void = { _ in }
        var updateNow: () -> Void = {}
        var confirm: () -> Void = {}
        var cancel: () -> Void = {}
    }

    let pane: UpdatePolicy.Pane
    var install = UpdateInstallPolicy.Pane()
    var installAvailable = false
    @Binding var automatic: Bool
    /// Automatically update Sill (UpdateAutoPolicy): shown only in a build with Update Now. Settings is the only
    /// place that turns it on (AppUpdater.setAutomaticUpdate).
    var autoSwitch = UpdateAutoPolicy.Switch()
    var autoUpdate: Binding<Bool> = .constant(false)
    /// "Use nightly builds" (plan §16): shown only where Update Now is and a nightly key is compiled in.
    var nightlySwitch = UpdateAutoPolicy.Switch()
    var nightly: Binding<Bool> = .constant(false)
    var actions = Actions()

    var body: some View {
        Section {
            Toggle("Check for updates automatically", isOn: $automatic)
            if autoSwitch.shown {
                Toggle("Automatically update Sill", isOn: autoUpdate)
                    .disabled(!autoSwitch.enabled)
                // Why it can't act here; said once (Update Now's row may say the same refusal under its button).
                if let note = autoSwitch.note, note != install.note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if nightlySwitch.shown {
                Toggle("Use nightly builds", isOn: nightly)
                    .disabled(!nightlySwitch.enabled)
                if let note = nightlySwitch.note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            LabeledContent {
                HStack(spacing: 8) {
                    if install.updateNow {
                        Button(install.updateNowTitle) { actions.updateNow() }
                            .disabled(!install.updateNowEnabled)
                    }
                    if let url = pane.releasePage {
                        Button("Open Release Page…") { actions.openRelease(url) }
                    }
                    Button("Check Now") { actions.checkNow() }
                        .disabled(!pane.canCheck || install.busy)
                }
            } label: {
                // The line, and under it on a line of its own the download's size ("2.4 of 5.9 MB").
                VStack(alignment: .leading, spacing: 2) {
                    // After an update the person started: "Sill 0.6.3 was installed successfully.", in green.
                    if let installed = install.installed {
                        Text(installed)
                            .foregroundStyle(Color.green)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(install.line ?? pane.line)
                        .foregroundStyle((install.line != nil ? install.failed : pane.failed) ? Color.orange : Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail = install.detail {
                        Text(detail)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            // VoiceOver hears Check Now's result, which arrives after the click.
            .onChange(of: pane.resultID) { _, _ in
                AccessibilityNotification.Announcement(pane.line).post()
            }
            // …and each step of an update, and its question.
            .onChange(of: install.announce) { _, line in
                if let line { AccessibilityNotification.Announcement(line).post() }
            }
            if install.progress != nil || install.spinning {
                HStack(spacing: 8) {
                    if let progress = install.progress {
                        ProgressView(value: progress)
                    } else {
                        ProgressView().controlSize(.small)
                        Spacer(minLength: 0)
                    }
                    if install.cancel, install.question == nil {
                        Button("Cancel") { actions.cancel() }
                    }
                }
            }
            if let question = install.question {
                VStack(alignment: .leading, spacing: 8) {
                    Text(question)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button(install.confirmTitle ?? String(localized: "Update")) { actions.confirm() }
                        Button("Cancel") { actions.cancel() }
                    }
                }
            }
            // A copy the automatic update checked waits for its moment: its Cancel beside the note (no progress
            // bar or question to carry it).
            let waitingCancel = install.cancel && install.progress == nil && !install.spinning && install.question == nil
            if let note = install.note {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if waitingCancel {
                        Spacer(minLength: 8)
                        Button("Cancel") { actions.cancel() }
                    }
                }
            } else if waitingCancel {
                HStack {
                    Spacer()
                    Button("Cancel") { actions.cancel() }
                }
            }
        } footer: {
            Footnote(installAvailable ? UpdateInstallPolicy.footnote(automatic: autoSwitch.shown && autoUpdate.wrappedValue,
                                                                     nightly: nightlySwitch.shown && nightly.wrappedValue) : UpdatePolicy.footnote)
        }
    }
}

// MARK: Streaming

private struct StreamingPane: View {
    let model: AppModel
    @Bindable var settings: HostSettings

    var body: some View {
        Form {
            Section {
                Picker("Frame rate limit", selection: $settings.config.maxFPS) {
                    ForEach(SettingsChoices.maxFPS, id: \.self) { Text("\($0) fps").tag($0) }   // 30 too since 0.7.1 (#489), and 40 and 80 (2026-12-27)
                }
                .pickerStyle(.segmented)
                Picker("Quality", selection: $settings.config.bitrate) {
                    ForEach(QualityPreset.allCases) { Text($0.title).tag($0.rawValue) }
                    if QualityPreset(rawValue: settings.config.bitrate) == nil {
                        Text(QualityPreset.title(forBitrate: settings.config.bitrate)).tag(settings.config.bitrate)
                    }
                }
                Picker("Resolution", selection: $settings.config.captureScale) {
                    Text("Retina").tag(CGFloat(2))
                    Text("Standard").tag(CGFloat(1))
                }
            } footer: {
                Footnote(String(localized: "Each device has its own Frame Rate, up to this limit. Picking a higher one on a device raises the limit. Quality is per 60 fps; a 120 fps stream gets twice as much. \(QualityPreset.fastLinkNote) Changes apply at once: the current stream restarts for a moment."))
            }
            // Away from home (docs/remote-bundle-plan.md §5): its own quality, which a device away
            // sets too; the menu's Quality and Resolution stay the home ones.
            Section {
                Picker("Quality", selection: $settings.config.awayBitrate) {
                    ForEach(QualityPreset.allCases) { Text($0.title).tag($0.rawValue) }
                    if QualityPreset(rawValue: settings.config.awayBitrate) == nil {
                        Text(QualityPreset.title(forBitrate: settings.config.awayBitrate)).tag(settings.config.awayBitrate)
                    }
                }
                Picker("Resolution", selection: $settings.config.awayCaptureScale) {
                    Text("Retina").tag(CGFloat(2))
                    Text("Standard").tag(CGFloat(1))
                }
            } header: {
                Text("Away from home")
            } footer: {
                Footnote(model.coordinator?.status.snapshot.away == true
                         ? String(localized: "Sill streams at these while every connected device is away from home, through a VPN or over the internet, so a slow connection never starts at your home quality. A device away from home changes these, and never your Quality and Resolution above. Streaming at these now.")
                         : String(localized: "Sill streams at these while every connected device is away from home, through a VPN or over the internet, so a slow connection never starts at your home quality. A device away from home changes these, and never your Quality and Resolution above."))
            }
            Section {
                Toggle("Prioritize encoding speed", isOn: $settings.config.prioritizeSpeed)
            } footer: {
                Footnote(String(localized: "Lower latency when the Mac is busy, at a softer picture."))
            }
            // The Mac's sound (docs/audio-plan.md §6), a beta: its switch and its footnote say so. A device's
            // Settings panel turns it on and off too, for every device, and mutes it for that device alone
            // (Q8 as Noah revised it on 2026-10-27).
            Section {
                Toggle("Send audio (beta)", isOn: $settings.config.sendAudio)
                if settings.config.sendAudio, let sound = model.coordinator?.status.snapshot.audio, let problem = sound.problem {
                    Warning(sound.leftOff ? String(localized: "Sill couldn’t get the sound: macOS didn’t answer. It’s off until a device connects again.") : String(localized: "Sill \(problem). The picture is unaffected."))
                }
            } footer: {
                Footnote(String(localized: "Beta. Devices play the sound of what you stream: all of the streamed window’s app, or every app for the Desktop. The Mac keeps playing it too. A connected iPhone or iPad can also turn this on or off from Sill’s Settings there, and mute it for itself alone. Nothing is recorded on this Mac. An iPhone or iPad can save what it shows as a video, with this sound."))
            }
            // Devices' fingers as touches (NativeTouchHub): at once, no restart; off removes the touchscreen.
            NativeTouchSection(on: $settings.config.nativeTouch, macOSTakesIt: NativeTouchSettings.macOSTakesIt,
                               canMake: PadEntitlement.present(), accessibility: model.permissions.accessibility)
            // Devices' game controllers (PadHub, docs/game-controller-plan.md), a beta: at once, no restart; off removes
            // every player.
            ControllersSection(on: $settings.config.deviceControllers, canMake: PadEntitlement.present(),
                               players: model.coordinator?.status.snapshot.controllerPlayers ?? [])
            // A device's microphone as Sill Microphone (docs/microphone-plan.md §7), a beta, off unless turned on: the
            // switch, and while it is on, what Sill Microphone needs and the button that does it.
            MicrophoneSection(on: $settings.config.deviceMicrophone,
                              state: model.coordinator?.status.snapshot.microphoneSetup ?? .unavailable,
                              busy: model.microphoneInstaller.busy,
                              failure: model.microphoneInstaller.failure ?? model.coordinator?.status.snapshot.microphoneTrouble) { action in
                model.microphoneInstaller.run(action)
            }
            // Sill Camera (docs/camera-plan.md §10, step 8), after Send audio as the 2026-11-18 overview's Q15 places it:
            // off by default, and off asks nothing of macOS; on, Sill asks macOS to activate Sill Camera and says here
            // what it needs. At once, no restart.
            CameraSection(on: $settings.config.deviceCamera, fills: $settings.config.cameraFillsUpright, state: model.cameraState, macOS: CameraExtensionManager.macOS,
                          actions: CameraSection.Actions(open: { CameraExtensionManager.open($0) },
                                                         tryAgain: { model.camera.tryAgain() },
                                                         remove: { model.removeSillCamera() }))
            if let snapshot = model.coordinator?.status.snapshot, snapshot.softwareEncoder {
                Section {
                    Label(snapshot.hardwareEncoderStuck
                          ? String(localized: "The hardware encoder is stuck, so streams use the software encoder: up to 60 fps at Standard resolution. Restarting the Mac fixes this.")
                          : String(localized: "The hardware encoder is busy or not answering, so streams use the software encoder: up to 60 fps at Standard resolution. Sill switches back by itself once it keeps up again."),
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
        }
    }
}

// MARK: Camera

/// The second of the two sections under Settings › Streaming's "Camera and Microphone (beta)", whose heading stands over the first,
/// the microphone's (docs/camera-plan.md §10, §11): Use iPhone and iPad
/// cameras, Sill Camera's line in the state it is in (CameraExtensionPolicy.words), its button and Remove Sill
/// Camera…. Plain values in, so the previews draw every state (DebugHooks); the buttons only call back.
struct CameraSection: View {
    @Binding var on: Bool
    /// Crop an upright picture to fill the frame, shown while the switch above it is on.
    @Binding var fills: Bool
    let state: CameraExtensionState
    let macOS: Int
    var actions = Actions()

    struct Actions {
        var open: (CameraExtensionPolicy.Pane) -> Void = { _ in }
        var tryAgain: () -> Void = {}
        var remove: () -> Void = {}
    }

    var body: some View {
        let words = CameraExtensionPolicy.words(state, macOS: macOS)
        Section {
            Toggle(CameraExtensionPolicy.Copy.toggle, isOn: $on)
            if let line = words.line {
                VStack(alignment: .leading, spacing: 6) {
                    if words.attention {
                        Warning(line)
                    } else {
                        Text(line).fixedSize(horizontal: false, vertical: true)
                    }
                    if words.button != nil || words.remove {
                        HStack {
                            switch words.button {
                            case .openSettings(let pane)?:
                                Button(CameraExtensionPolicy.Copy.openSettings) { actions.open(pane) }
                            case .tryAgain?:
                                Button(CameraExtensionPolicy.Copy.tryAgain) { actions.tryAgain() }
                            case nil:
                                EmptyView()
                            }
                            if words.remove {
                                Button(CameraExtensionPolicy.Copy.remove) { actions.remove() }
                            }
                        }
                    }
                }
            }
            if on { Toggle(CameraExtensionPolicy.Copy.cropToggle, isOn: $fills) }
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Footnote(CameraExtensionPolicy.Copy.footnote)
                if on { Footnote(CameraExtensionPolicy.Copy.cropFootnote) }
            }
        }
    }
}

// MARK: Virtual Display

private struct VirtualDisplayPane: View {
    let model: AppModel
    @Bindable var settings: HostSettings
    /// The previews' status in place of the host's (DebugHooks).
    var previewStatus: HostStatusSnapshot?
    @State private var retrying = false

    var body: some View {
        let snapshot = previewStatus ?? model.coordinator?.status.snapshot ?? HostStatusSnapshot()
        Form {
            Section {
                Toggle("Virtual Display", isOn: $settings.config.virtualDisplay)
                // Whichever way a window streams (issue #518): on the virtual display, or sized where it is.
                Toggle(isOn: $settings.config.fillPicture) {
                    Text(FillPictureWords.macSwitch)
                    Text(FillPictureWords.macNote)
                }
                Toggle(isOn: $settings.config.followsFullScreenApps) {
                    Text(FullScreenPick.Handover.macSwitch)
                    Text(FullScreenPick.Handover.macNote)
                }
            } footer: {
                Footnote(String(localized: "Sill moves the window you pick onto an invisible display made for your device, so it keeps updating when other windows cover it and text is drawn at your device’s scale. The window leaves this screen while it streams and comes back when you stop streaming or quit Sill. A device with Bring Windows to the Desktop on, in its own Settings, brings windows to its Desktop instead."))
            }
            Section {
                LabeledContent("Status") {
                    HStack(spacing: 8) {
                        Text(statusText(snapshot))
                            .multilineTextAlignment(.trailing)
                        if canRetry(snapshot) {
                            Button("Try Again") {
                                retrying = true
                                Task { @MainActor in
                                    // The guard for #380 first: it holds every display Sill makes.
                                    if snapshot.displayMakeHeld {
                                        model.coordinator?.tryDisplaysAgain()
                                    } else {
                                        await model.coordinator?.retryVirtualDisplay()
                                    }
                                    retrying = false
                                }
                            }
                            .disabled(retrying || model.coordinator == nil)
                        }
                    }
                }
                if settings.config.virtualDisplay, let failure = snapshot.lastStageFailure {
                    LabeledContent("Last window") {
                        Text("Streamed where it is: \(failure)").multilineTextAlignment(.trailing)
                    }
                }
            } footer: {
                Footnote(String(localized: "Uses a private macOS interface (CGVirtualDisplay). If a macOS update breaks it, Sill streams the window where it is."))
            }
            // The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18; HostConfig.virtualDesktop, off
            // by default): a desktop of Sill's own after this Mac's screens, its size and rate by default the device's (Noah,
            // 2026-11-18), which the person may choose instead ("allow the user to select resolution"); its status.
            VirtualDesktopSection(on: $settings.config.virtualDesktop,
                                  onlyShown: $settings.config.virtualDesktopOnlyWhileShown, wait: $settings.config.virtualDesktopWait,
                                  size: $settings.config.virtualDesktopSize, hz: $settings.config.virtualDesktopHz, snapshot: snapshot,
                                  accessibility: model.permissions.accessibility,
                                  tryAgain: model.coordinator.map { c in { c.tryDisplaysAgain() } },
                                  known: settings.knownDevices, hdr: $settings.config.hdr)
            // A Mac with no working screen (PR #200, #61, #298): Sill's own display, on by default (Noah on #61), with a
            // switch of its own (Noah, 2026-11-18: "Anything that it would make sense to add a toggle to you should add a
            // toggle"), apart from Virtual Display, which is the windows'. A row while the display exists.
            Section {
                Toggle("Make a display when this Mac has no screen", isOn: $settings.config.headlessDisplay)
                if let line = StatusText.sillDisplayLine(snapshot.sillDisplay, showing: snapshot.stream?.onSillDisplay == true) {
                    LabeledContent("Sill’s display") {
                        Text(line).multilineTextAlignment(.trailing)
                    }
                }
            } header: {
                Text("A Mac with no screen")
            } footer: {
                Footnote(StatusText.noScreenFootnote)
            }
        }
    }

    private func statusText(_ s: HostStatusSnapshot) -> String {
        let sr = model.permissions.screenRecording, ax = model.permissions.accessibility
        if s.virtualDisplayAPIMissing, let problem = s.virtualDisplayProblem {
            return String(localized: "Not available on this version of macOS: \(problem)")
        }
        if s.displayMakeHeld { return StatusText.displayGuardHeld }
        if !sr && !ax { return String(localized: "Needs Screen Recording and Accessibility") }
        if !ax { return String(localized: "Needs Accessibility") }
        if !sr { return String(localized: "Needs Screen Recording") }
        if let problem = s.virtualDisplayProblem { return String(localized: "Off for this session: \(problem)") }
        return String(localized: "Available")
    }

    /// A run-level disable (the system removed the display too often) can be retried; a missing
    /// API or permission cannot. The guard for #380 (DisplayMakeGuard) is lifted by Try Again alone.
    private func canRetry(_ s: HostStatusSnapshot) -> Bool {
        if s.virtualDisplayAPIMissing { return false }
        if s.displayMakeHeld { return true }
        return s.virtualDisplayProblem != nil && model.permissions.allGranted
    }
}

/// Settings › Displays' Virtual Desktop section: the switch, the size and rate the person may choose (This device by
/// default), and what it is doing now (VirtualDesktopWords: every sentence that names it). Resolution's Custom… (part B of
/// 2026-11-25; Noah, 2026-11-24: custom sizes and rates "up to 2x native resolution of device panel and 120Hz"): a width
/// and a height in pixels, Retina or not, a rate of 24 to 120 Hz (none: Automatic), refused with one sentence over the
/// largest budget among the devices this Mac knows (VirtualDesktopBudget), each known device's line beside it (as it is,
/// or scaled for it), and what this Mac's encoder carries of the size in use (`encoderNote`). Open apps on the Virtual
/// Desktop's row (HostConfig.virtualDesktopApps, 2026-11-29) is gone: a device's own Bring Windows to the Desktop took its
/// place (Noah, 2026-12-15), and the footnote after the section's own says it (DesktopPick.macFootnote); the setting stays,
/// unseen, for devices on Sill 0.7.x. Under the switch, Remove it when no device shows it (HostConfig
/// .virtualDesktopOnlyWhileShown, off by default: it stays while its device is connected; Noah, 2026-12-24) and the wait,
/// Keep it after your device disconnects, or with that switch on after no device shows it (.virtualDesktopWait: 30 seconds
/// by default, or 5; Noah, 2026-11-29 and 2026-12-26), in the form of Settings › Devices' Stay dark after the last device leaves, both
/// disabled while the Virtual Desktop is off; the footnote and the status say the wait chosen and what it counts from.
struct VirtualDesktopSection: View {
    @Binding var on: Bool
    @Binding var onlyShown: Bool
    @Binding var wait: HostConfig.VirtualDesktopWait
    @Binding var size: String
    @Binding var hz: Int
    let snapshot: HostStatusSnapshot
    let accessibility: Bool
    /// The coordinator's Try Again for the guard for #380; nil without one (the previews).
    let tryAgain: (() -> Void)?
    /// The devices this Mac knows (HostSettings.knownDevices), for Custom…'s ceiling and lines.
    var known: [VirtualDesktopBudget.Device] = []
    /// Color, HDR's choice (HostConfig.hdr): its row only on a Mac that can stream it (`snapshot.hdrAvailable`).
    var hdr: Binding<HDRChoice>?

    /// Custom…'s fields: what is typed, before Use This Size takes it.
    @State private var customOpen: Bool
    @State private var widthText: String
    @State private var heightText: String
    @State private var retina: Bool
    @State private var rateText: String

    /// Custom…'s tag in the Resolution picker.
    static let customTag = "custom"

    /// `draft`: Custom…'s fields as given (the previews: width, height, Retina, rate; "" for one not typed); nil: from the
    /// size in use when it is one typed, else empty.
    init(on: Binding<Bool>, onlyShown: Binding<Bool>, wait: Binding<HostConfig.VirtualDesktopWait>, size: Binding<String>, hz: Binding<Int>,
         snapshot: HostStatusSnapshot, accessibility: Bool, tryAgain: (() -> Void)?, known: [VirtualDesktopBudget.Device] = [],
         hdr: Binding<HDRChoice>? = nil, draft: (width: String, height: String, retina: Bool, hz: String)? = nil) {
        _on = on; _onlyShown = onlyShown; _wait = wait; _size = size; _hz = hz
        self.snapshot = snapshot; self.accessibility = accessibility; self.tryAgain = tryAgain; self.known = known
        self.hdr = hdr
        let typed = Self.isCustom(size.wrappedValue) ? VirtualDesktopBudget.fields(size.wrappedValue) : nil
        _customOpen = State(initialValue: draft != nil || typed != nil)
        _widthText = State(initialValue: draft?.width ?? typed.map { String($0.width) } ?? "")
        _heightText = State(initialValue: draft?.height ?? typed.map { String($0.height) } ?? "")
        _retina = State(initialValue: draft?.retina ?? typed?.retina ?? true)
        _rateText = State(initialValue: draft?.hz ?? (typed != nil && hz.wrappedValue != 0 ? String(hz.wrappedValue) : ""))
    }

    var body: some View {
        Section {
            Toggle(VirtualDesktopWords.macSwitch, isOn: $on)
            Toggle(isOn: $onlyShown) {
                Text(VirtualDesktopWords.onlyShownMacSwitch)
                Text(VirtualDesktopWords.onlyShownMacNote)
            }
            .disabled(!on)
            Picker(VirtualDesktopWords.waitMacPicker(onlyShown: onlyShown), selection: $wait) {
                ForEach(HostConfig.VirtualDesktopWait.allCases, id: \.self) { choice in
                    Text(VirtualDesktopWords.waitChoice(seconds: choice.rawValue)).tag(choice)
                }
            }
            .disabled(!on)
            Picker("Resolution", selection: resolution) {
                ForEach(VirtualDesktopSize.choiceIDs, id: \.self) { id in
                    Text(Self.sizeTitle(id)).tag(id)
                }
                Text("Custom…", comment: "A choice of Resolution: a size of one’s own").tag(Self.customTag)
            }
            if customOpen {
                customEntry
            } else {
                Picker("Refresh rate", selection: $hz) {
                    ForEach(Self.rates(including: hz), id: \.self) { hz in
                        Text(Self.rateTitle(hz)).tag(hz)
                    }
                }
            }
            if snapshot.hdrAvailable, let hdr {
                // The Virtual Desktop's or not: the Mac's own HDR screens follow it too.
                LabeledContent(HDRWords.row) { ColorSegments(choice: hdr, choices: HDRChoice.offered) }
            }
            LabeledContent("Status") {
                HStack(spacing: 8) {
                    Text(statusText).multilineTextAlignment(.trailing)
                    // The guard for #380 holds every display Sill makes: Try Again lifts it.
                    if snapshot.displayMakeHeld {
                        Button("Try Again") { tryAgain?() }
                            .disabled(tryAgain == nil)
                    }
                }
            }
        } header: {
            Text(VirtualDesktopWords.name)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Footnote(VirtualDesktopWords.macFootnote(seconds: wait.rawValue, onlyShown: onlyShown))
                Footnote(DesktopPick.macFootnote)
                Footnote(VirtualDesktopWords.pickersFootnote)
                if snapshot.hdrAvailable, hdr != nil { Footnote(HDRWords.macFootnote) }
                if !customOpen, Self.wide(size) { Footnote(VirtualDesktopWords.wideFootnote) }
            }
        }
    }

    /// Resolution's selection: the size in use, or Custom… while its fields show; Custom… fills them from the size in use.
    private var resolution: Binding<String> {
        Binding(get: { customOpen ? Self.customTag : size },
                set: { pick in
                    if pick == Self.customTag {
                        if let f = VirtualDesktopBudget.fields(size) {
                            widthText = String(f.width); heightText = String(f.height); retina = f.retina
                        }
                        rateText = hz == 0 ? "" : String(hz)
                        customOpen = true
                    } else {
                        customOpen = false
                        size = pick
                    }
                })
    }

    /// Custom…'s fields, its one sentence or its lines, and Use This Size.
    @ViewBuilder private var customEntry: some View {
        // Each field's word as its placeholder, inside it: a Form's TextField would put its title in the label column.
        LabeledContent("Size") {
            HStack(spacing: 6) {
                TextField("Width", text: $widthText, prompt: Text("Width")).labelsHidden().frame(width: 72).multilineTextAlignment(.trailing)
                Text("×")
                TextField("Height", text: $heightText, prompt: Text("Height")).labelsHidden().frame(width: 72).multilineTextAlignment(.trailing)
                Text("pixels")
            }
        }
        Toggle("Retina (half as many points each way)", isOn: $retina)
        LabeledContent("Refresh rate") {
            HStack(spacing: 6) {
                TextField(Self.automaticRate, text: $rateText, prompt: Text(Self.automaticRate)).labelsHidden().frame(width: 84).multilineTextAlignment(.trailing)
                Text("Hz")
            }
        }
        let typed = entry
        LabeledContent {
            Button("Use This Size") {
                if case .success(let e) = typed {
                    size = VirtualDesktopSize.id(e.size)
                    hz = e.hz
                }
            }
            .disabled(!typed.ok || inUse)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(lines(typed).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.callout).foregroundStyle(typed.ok ? Color.secondary : Color.red)
                }
            }
        }
    }

    /// What is typed, judged: the size and rate, or why not (VirtualDesktopBudget.entry), the ceiling the largest budget
    /// among the devices this Mac knows. A rate left empty is the device's.
    private var entry: Result<(size: VirtualDesktopSize.Size, hz: Int), VirtualDesktopBudget.Refusal> {
        let rate = rateText.trimmingCharacters(in: .whitespaces)
        return VirtualDesktopBudget.entry(width: Int(widthText.trimmingCharacters(in: .whitespaces)),
                                          height: Int(heightText.trimmingCharacters(in: .whitespaces)), retina: retina,
                                          hz: rate.isEmpty ? 0 : Int(rate), ceiling: VirtualDesktopBudget.ceiling(known: known))
    }

    /// The entry is the size and rate in use already.
    private var inUse: Bool {
        if case .success(let e) = entry { return VirtualDesktopSize.id(e.size) == size && e.hz == hz }
        return false
    }

    /// Beside the entry: its one sentence when it is refused (nothing typed yet: what may be typed); else each device this
    /// Mac knows as it gets it, and what this Mac's encoder carries of it once it is in use and Sill has looked.
    private func lines(_ typed: Result<(size: VirtualDesktopSize.Size, hz: Int), VirtualDesktopBudget.Refusal>) -> [String] {
        let ceiling = VirtualDesktopBudget.ceiling(known: known)
        switch typed {
        case .failure(.missing) where widthText.isEmpty && heightText.isEmpty:
            return [VirtualDesktopBudget.upTo(ceiling, known: known)]
        case .failure(let r):
            return [VirtualDesktopBudget.sentence(r, known: known)]
        case .success(let e):
            let w = e.size.widthPt * e.size.scale, h = e.size.heightPt * e.size.scale
            var out = known.isEmpty ? [VirtualDesktopBudget.upTo(ceiling, known: [])]
                                    : known.map { VirtualDesktopBudget.deviceLine(width: w, height: h, hz: e.hz, device: $0, among: known) }
            let key = VirtualDesktopSize.id(e.size) + ":\(e.hz)"
            if snapshot.virtualDesktop.encoderFor == key, let enc = snapshot.virtualDesktop.encoder,
               let note = VirtualDesktopBudget.encoderLine(width: w, height: h, hz: e.hz, encoder: enc) {
                out.append(note)
            }
            return out
        }
    }

    /// A size typed (Custom…'s), not This device, the main display's or one of the list's.
    static func isCustom(_ id: String) -> Bool {
        !VirtualDesktopSize.choiceIDs.contains(id) && VirtualDesktopSize.custom(id) != nil
    }

    /// The Refresh Rate picker's rates: the list's, and a rate typed in Custom… while it is the one in use.
    static func rates(including hz: Int) -> [Int] {
        VirtualDesktopSize.rateChoices.contains(hz) || !VirtualDesktopSize.rateAllowed(hz) ? VirtualDesktopSize.rateChoices
            : VirtualDesktopSize.rateChoices + [hz]
    }

    /// In the empty field of Custom…'s refresh rate.
    private static var automaticRate: String {
        String(localized: "Automatic (Refresh Rate)", defaultValue: "Automatic", comment: "Refresh Rate: the device’s own")
    }

    /// A choice of Refresh rate, as it reads in the menu (VirtualDesktopSize.rateWords is the log's, in English).
    private static func rateTitle(_ hz: Int) -> String { hz == 0 ? automaticRate : VirtualDesktopSize.rateWords(hz) }

    /// "Match the device", "Same as main display", "1920 × 1080 (Retina)" (VirtualDesktopSize.words is the log's, in English).
    private static func sizeWords(_ id: String) -> String {
        switch VirtualDesktopSize.choice(id) ?? .device {
        case .device: return String(localized: "Match the device")
        case .main: return String(localized: "Same as main display")
        case .fixed: return VirtualDesktopSize.words(id)
        }
    }

    /// `sizeWords`, the main display's with its size now: "Same as main display (1512 × 982)".
    private static func sizeTitle(_ id: String) -> String {
        guard id == VirtualDesktopSize.mainChoice, let mode = CGDisplayCopyDisplayMode(CGMainDisplayID()), mode.width > 0,
              let main = VirtualDesktopSize.main(points: CGSize(width: mode.width, height: mode.height),
                                                 scale: max(1, Int((Double(mode.pixelWidth) / Double(mode.width)).rounded())))
        else { return sizeWords(id) }
        return sizeWords(id) + " (\(main.widthPt) × \(main.heightPt))"
    }

    /// A chosen size more than 4096 pixels wide (some Macs' encoders take none).
    private static func wide(_ id: String) -> Bool {
        if case .fixed(let s)? = VirtualDesktopSize.choice(id) { return s.widthPt * s.scale > 4096 }
        return false
    }

    /// What it is doing now: shown, made, or why it cannot be made; without Accessibility, that its windows stay where
    /// macOS puts them.
    private var statusText: String {
        let vd = snapshot.virtualDesktop
        if snapshot.displayMakeHeld { return StatusText.displayGuardHeld }
        if let note = vd.note { return note }
        if let d = snapshot.sillDisplay, d.virtualDesktop {
            return VirtualDesktopWords.status(widthPt: d.widthPt, heightPt: d.heightPt, hz: d.hz, device: d.device, shown: vd.shown,
                                              seconds: wait.rawValue, onlyShown: onlyShown)
                + (vd.shown && snapshot.hdr.runs.isOn ? HDRWords.macStatus : "")
        }
        if !accessibility { return VirtualDesktopWords.withoutAccessibility }
        return VirtualDesktopWords.available
    }
}

private extension Result {
    var ok: Bool { if case .success = self { return true } else { return false } }
}

// MARK: Permissions

private struct PermissionsPane: View {
    let model: AppModel

    var body: some View {
        let permissions = model.permissions
        let network = model.coordinator?.status.snapshot.network
        Form {
            Section {
                PermissionRow(title: String(localized: "Screen Recording"), allowed: permissions.screenRecording,
                              // Not "on this network": a device connected over Direct Wireless shares none.
                              explanation: String(localized: "Lets Sill capture the windows you pick on your iPhone or iPad, and their sound when Send Audio is on. Nothing is recorded or saved on this Mac; frames and sound go straight to your devices, which can save what they show as a video."),
                              button: model.settings.askedScreenRecording ? String(localized: "Open System Settings…") : String(localized: "Allow…")) {
                    permissions.requestScreenRecording()
                }
                AccessibilityRow(allowed: permissions.accessibility, asked: model.settings.askedAccessibility) {
                    permissions.requestAccessibility()
                }
                // Run 9 of PR #400 (AGENT-RULES rule 16): Silence this Mac's speakers too's, where it is offered (14.2 on).
                if DarkenPolicy.Speakers.offered(permissions.systemAudio) {
                    PermissionRow(title: DarkenPolicy.Speakers.rowTitle, allowed: DarkenPolicy.Speakers.rowAllowed(permissions.systemAudio),
                                  explanation: DarkenPolicy.Speakers.rowExplanation,
                                  button: DarkenPolicy.Speakers.rowButton(permissions.systemAudio)) {
                        permissions.requestSystemAudio()
                    }
                }
                // AGENT-RULES rule 16: Sill Microphone, while Use iPhone and iPad microphones is on or it is installed.
                let mic = model.coordinator?.status.snapshot.microphoneSetup ?? .unavailable
                if MicrophoneSetup.Copy.rowShown(switchOn: model.settings.config.deviceMicrophone, mic) {
                    MicrophoneRow(state: mic, busy: model.microphoneInstaller.busy != nil) {
                        switch mic {
                        case .setUp: model.microphoneInstaller.openSoundSettings()
                        case .notLoaded: model.microphoneInstaller.run(.restart)
                        case .missing, .old: model.microphoneInstaller.run(.install)
                        case .unavailable: break
                        }
                    }
                }
                // AGENT-RULES rule 16: Removable Volumes, for the Apps list's external drives (#370) and a files folder on one (#391).
                RemovableVolumesRow(access: permissions.removableVolumes) {
                    permissions.openPrivacyPane(RemovableVolumesPermission.anchor)
                }
                // AGENT-RULES rule 16: Documents, Desktop and Downloads, for a device's Open key (MacFolders). What Sill saw last:
                // showing it asks macOS nothing.
                let host = model.coordinator?.status.snapshot
                OpenFoldersRow(folders: host?.openFolders ?? MacFolders(), busy: host?.folderOut ?? true,
                               allow: { model.coordinator?.openFolder($0) }) {
                    permissions.openPrivacyPane(RemovableVolumesPermission.anchor)
                }
                // AGENT-RULES rule 16: Game Controllers, Apple's approval for devices' controllers (PadHub).
                ControllersRow(canMake: PadEntitlement.present()) {
                    if let url = URL(string: ControllerPermission.settingsURL) { NSWorkspace.shared.open(url) }
                }
                // AGENT-RULES rule 16: Native Touch, on a macOS that has it.
                if NativeTouchPermission.rowShown(macOSTakesIt: NativeTouchSettings.macOSTakesIt) {
                    NativeTouchRow(canMake: PadEntitlement.present(), accessibility: permissions.accessibility) {
                        permissions.openPrivacyPane("Privacy_Accessibility")
                    }
                }
                // AGENT-RULES rule 16: Sill Camera's approval and Sill's camera access (docs/camera-plan.md), as Settings ›
                // Streaming offers Use iPhone and iPad cameras: every Sill for Mac with it.
                CameraPermissionRow(title: CameraExtensionPolicy.RowCopy.extensionTitle,
                                    explanation: CameraExtensionPolicy.extensionExplanation(model.cameraState, macOS: CameraExtensionManager.macOS),
                                    row: CameraExtensionPolicy.extensionRow(model.cameraState, macOS: CameraExtensionManager.macOS)) {
                    CameraExtensionManager.open($0)
                }
                CameraPermissionRow(title: CameraExtensionPolicy.RowCopy.cameraTitle,
                                    explanation: CameraExtensionPolicy.RowCopy.cameraExplanation,
                                    row: CameraExtensionPolicy.cameraRow(permissions.camera)) {
                    CameraExtensionManager.open($0)
                }
            } footer: {
                Footnote(String(localized: "Access belongs to Sill itself. Access you gave Terminal for the SillHost command-line tool doesn’t carry over."))
            }
            if permissions.relaunchSuggested, !permissions.screenRecording {
                Section {
                    LabeledContent("Screen Recording starts working once Sill opens again.") {
                        Button(permissions.canRelaunch ? String(localized: "Relaunch Sill") : String(localized: "Quit Sill")) { permissions.relaunch() }
                    }
                }
            }
            if Self.networkNeedsHelp(network) {
                Section {
                    LabeledContent {
                        Button("Open Local Network…") { permissions.openPrivacyPane("Privacy_LocalNetwork") }
                    } label: {
                        Text("Local Network")
                        Text("If your iPhone or iPad can’t find this Mac, allow Sill in Privacy & Security › Local Network.")
                    }
                }
            }
            if permissions.allGranted {
                Section {
                    Label("You’re all set. Open Sill on your iPhone or iPad.", systemImage: "checkmark.seal.fill")
                }
            }
        }
    }

    private static func networkNeedsHelp(_ network: HostStatusSnapshot.Network?) -> Bool {
        switch network {
        case .waiting, .failed: return true
        default: return false
        }
    }
}

/// One permission's row (Settings › Permissions; DebugHooks draws System Audio Recording's in each state).
struct PermissionRow: View {
    let title: String
    let allowed: Bool
    let explanation: String
    let button: String
    let action: () -> Void

    var body: some View {
        LabeledContent {
            if allowed {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button(button, action: action)
                }
            }
        } label: {
            Text(title)
            Text(explanation)
        }
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}

/// Accessibility's row (Settings › Permissions): while it is not allowed, where macOS keeps it if not under that name
/// (AccessibilityPlace). DebugHooks draws it on each macOS.
struct AccessibilityRow: View {
    let allowed: Bool
    let asked: Bool
    var place = AccessibilityPlace.current
    let action: () -> Void

    private static let explanation = String(localized: "Lets your iPhone or iPad click, scroll and type on this Mac, and lets Sill move and size the window it streams, and move windows off the Virtual Desktop and back.")

    var body: some View {
        PermissionRow(title: String(localized: "Accessibility"), allowed: allowed,
                      explanation: [Self.explanation, allowed ? nil : place.rowHint].compactMap { $0 }.joined(separator: sentenceGap),
                      button: asked ? String(localized: "Open System Settings…") : String(localized: "Allow…"), action: action)
    }
}

/// Game Controllers' row (Settings › Permissions; AGENT-RULES rule 16) in the form of PermissionRow: "Allowed" for a
/// version of Sill that carries Apple's approval, else plain words; the button opens System Settings › Game
/// Controllers either way (ControllerPermission). DebugHooks draws it in each state.
struct ControllersRow: View {
    let canMake: Bool
    let open: () -> Void

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                switch ControllerPermission.status(canMake: canMake) {
                case .allowed:
                    Label(RemovableVolumesPermission.allowed, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                case .words(let words):
                    Text(words)
                        .foregroundStyle(.secondary)
                }
                Button(ControllerPermission.openSettings, action: open)
            }
        } label: {
            Text(ControllerPermission.title)
            Text(ControllerPermission.explanation)
        }
    }
}

/// Native Touch's name with its badge, on both of its rows: the first-time setup's badge on the device, amber in a thin capsule, in
/// this window's smaller type and in light and dark.
struct NativeTouchName: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let amber = scheme == .dark ? Color(.sRGB, red: 1, green: 196 / 255, blue: 107 / 255) : Color(.sRGB, red: 138 / 255, green: 75 / 255, blue: 0)
        HStack(spacing: 6) {
            Text(NativeTouchPermission.title)
            Text(NativeTouchPermission.badge)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(amber)
                .padding(.horizontal, 7)
                .frame(minHeight: 16)
                .background {
                    Capsule().fill(Color(.sRGB, red: 1, green: 180 / 255, blue: 80 / 255, opacity: 0.15))
                    Capsule().strokeBorder(amber.opacity(0.62), lineWidth: 1)
                }
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NativeTouchPermission.spoken)
    }
}

/// Native Touch's row (Settings › Permissions; AGENT-RULES rule 16) in the form of Game Controllers' (NativeTouchPermission).
struct NativeTouchRow: View {
    let canMake: Bool
    let accessibility: Bool
    let open: () -> Void

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                switch NativeTouchPermission.status(canMake: canMake, accessibility: accessibility) {
                case .allowed:
                    Label(RemovableVolumesPermission.allowed, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                case .words(let words):
                    Text(words)
                        .foregroundStyle(.secondary)
                }
                Button(NativeTouchPermission.openSettings, action: open)
            }
        } label: {
            NativeTouchName()
            Text(NativeTouchPermission.explanation(accessibility: accessibility))
        }
    }
}

/// Settings › Streaming's Native Touch: the switch, what is missing, and the footnote (NativeTouchPermission's words). Before
/// macOS 27.3 the switch is dimmed and reads off, and what is saved stays.
struct NativeTouchSection: View {
    @Binding var on: Bool
    let macOSTakesIt: Bool
    let canMake: Bool
    let accessibility: Bool

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { NativeTouchPermission.switchOn(on, macOSTakesIt: macOSTakesIt) }, set: { on = $0 })) { NativeTouchName() }
                .disabled(!macOSTakesIt)
            if let line = NativeTouchPermission.line(on: on, macOSTakesIt: macOSTakesIt, canMake: canMake, accessibility: accessibility) {
                if line.warns { Warning(line.words) } else { Text(line.words).foregroundStyle(.secondary) }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Footnote(NativeTouchPermission.footnote)
                if macOSTakesIt { Footnote(NativeTouchPermission.whenTouchesStop) }
            }
        }
    }
}

/// Settings › Streaming's game controllers: the switch, what is missing or who plays, and the footnote
/// (ControllerPermission's words).
struct ControllersSection: View {
    @Binding var on: Bool
    let canMake: Bool
    let players: [String]

    var body: some View {
        Section {
            Toggle(ControllerPermission.toggle, isOn: $on)
            if let line = ControllerPermission.line(on: on, canMake: canMake, players: players) {
                if ControllerPermission.lineWarns(on: on, canMake: canMake) { Warning(line) } else { Text(line).foregroundStyle(.secondary) }
            }
        } footer: {
            Footnote(ControllerPermission.footnote)
        }
    }
}

/// Sill Camera's and Camera's rows (Settings › Permissions; AGENT-RULES rule 16) in the form of PermissionRow, with
/// plain words where there is nothing to allow (CameraExtensionPolicy.Row). DebugHooks draws them in each state.
struct CameraPermissionRow: View {
    let title: String
    let explanation: String
    let row: CameraExtensionPolicy.Row
    let open: (CameraExtensionPolicy.Pane) -> Void

    var body: some View {
        LabeledContent {
            switch row {
            case .allowed:
                Label(CameraExtensionPolicy.RowCopy.allowed, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .button(let button, let warning, let pane):
                HStack(spacing: 6) {
                    if warning {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    Button(button) { open(pane) }
                }
            case .words(let words):
                Text(words)
                    .foregroundStyle(.secondary)
            }
        } label: {
            Text(title)
            Text(explanation)
        }
    }
}

/// Removable Volumes' row (Settings › Permissions; AGENT-RULES rule 16) in the form of PermissionRow, with a third
/// state: plain words while macOS has not asked, when Sill is not yet listed in Files & Folders
/// (RemovableVolumesPermission.status). DebugHooks draws it in each state.
struct RemovableVolumesRow: View {
    let access: RemovableVolumesPermission.Access
    let open: () -> Void

    var body: some View {
        LabeledContent {
            switch RemovableVolumesPermission.status(access) {
            case .allowed:
                Label(RemovableVolumesPermission.allowed, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .button(let title, let warning):
                HStack(spacing: 6) {
                    if warning {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    Button(title, action: open)
                }
            case .words(let words):
                Text(words)
                    .foregroundStyle(.secondary)
            }
        } label: {
            Text(RemovableVolumesPermission.title)
            Text(RemovableVolumesPermission.explanation)
        }
    }
}
