import AppKit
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
    /// …and Virtual Display's with this host status (Sill's display for a Mac with no screen, the guard for #380).
    var previewStatus: HostStatusSnapshot?

    var body: some View {
        Group {
            switch tab {
            case .general: GeneralPane(model: model, settings: model.settings, previewUpdates: previewUpdates,
                                       previewClipboardAccess: previewClipboardAccess, previewFirewall: previewFirewall)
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

    private static let runsFromApplications = Bundle.main.bundlePath.hasPrefix("/Applications/")

    var body: some View {
        Form {
            Section {
                Toggle(NSLocalizedString("Launch at login", comment: ""), isOn: Binding(get: { model.loginItem.isOn }, set: { model.loginItem.set($0) }))
                    .disabled(!model.loginItem.available)
                if !model.loginItem.available {
                    Footnote(NSLocalizedString("Available when Sill runs from its app bundle.", comment: ""))
                } else if model.loginItem.needsApproval {
                    LabeledContent(NSLocalizedString("Waiting for your approval", comment: "")) {
                        Button(NSLocalizedString("Approve in System Settings…", comment: "")) { model.loginItem.openSystemSettings() }
                    }
                }
                if let error = model.loginItem.error {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
            }
            Section {
                LabeledContent(NSLocalizedString("Running from", comment: "")) {
                    Text(Bundle.main.bundlePath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                if !Self.runsFromApplications {
                    Label(NSLocalizedString("The login item and the permissions follow this copy of Sill. Keep one copy, in Applications.", comment: ""),
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            Section {
                LabeledContent(NSLocalizedString("Visible on your network as", comment: "")) { Text(networkName) }
            } footer: {
                HStack(spacing: 4) {
                    Text(NSLocalizedString("This is the Mac’s name.", comment: ""))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button(NSLocalizedString("Change It in Sharing Settings…", comment: "")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Sharing-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.link)
                    .font(.footnote)
                    Spacer(minLength: 0)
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
            Section {
                Toggle(NSLocalizedString("Direct wireless connection", comment: ""), isOn: $settings.config.directWireless)
            } footer: {
                Footnote(NSLocalizedString("Lets your iPhone and iPad connect when they’re near this Mac, even without a shared Wi\u{2011}Fi network, the way AirDrop does. While it’s on, this Mac’s Wi\u{2011}Fi keeps stepping away from your network, so streaming over Wi\u{2011}Fi can stutter. Anyone nearby with Sill can find this Mac; only devices you paired can connect, unless Require pairing is off.", comment: ""))
            }
            // The clipboard both ways (HostClipboard): at once, no restart. Each device has its own
            // switch too. macOS's answer is read with the permissions (once a second while this pane
            // shows, and when Sill becomes active), never in a preview.
            ClipboardSection(shareClipboard: $settings.config.shareClipboard,
                             access: previewClipboardAccess ?? model.permissions.clipboardAccess,
                             allow: { model.permissions.allowClipboard() })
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
                    Button(NSLocalizedString("Show Log…", comment: "")) { model.showLog?() }
                    Button(NSLocalizedString("Reveal Log File", comment: "")) {
                        if let url = HostLog.shared.fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    }
                    .disabled(HostLog.shared.fileURL == nil)
                }
            }
            Section {
                // A way out when the status item is hidden (a crowded menu bar, the notch).
                Button(NSLocalizedString("Quit Sill", comment: "")) { NSApp.terminate(nil) }
            } footer: {
                Footnote(String(format: NSLocalizedString("Sill %1$@ (%2$@). Free and open source.", comment: ""), String(describing: AppModel.version), String(describing: AppModel.build)))
            }
        }
    }

    private var networkName: String {
        let snapshot = model.coordinator?.status.snapshot ?? HostStatusSnapshot()
        switch snapshot.network {
        case .advertising(let name): return "“\(name)”"
        case .notAdvertised: return NSLocalizedString("Not advertised (test pattern mode)", comment: "")
        case .failed: return NSLocalizedString("Not visible (the listener failed)", comment: "")
        case .waiting: return NSLocalizedString("Not yet (waiting for the network)", comment: "")
        case .starting, .registering: return NSLocalizedString("Registering…", comment: "")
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
                            Button(copied ? NSLocalizedString("Copied", comment: "") : NSLocalizedString("Copy", comment: "")) { copy(command) }
                                .help(NSLocalizedString("Copies the command, to paste into Terminal", comment: ""))
                        }
                    }
                } label: {
                    Text(NSLocalizedString("Firewall", comment: ""))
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
        AccessibilityNotification.Announcement(NSLocalizedString("Copied", comment: "")).post()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}

// MARK: Clipboard

/// Share clipboard with devices (HostClipboard, docs/clipboard-plan.md): the switch and its footnote,
/// and while the switch is on and macOS does not allow every read Sill makes on its own
/// (ClipboardPolicy.MacAccess), why what is copied here stays on this Mac and the way to allow it.
/// Drawn alone in the previews in each of macOS's answers (DebugHooks).
struct ClipboardSection: View {
    @Binding var shareClipboard: Bool
    let access: ClipboardPolicy.MacAccess
    var allow: () -> Void = {}

    var body: some View {
        Section {
            Toggle(NSLocalizedString("Share clipboard with devices", comment: ""), isOn: $shareClipboard)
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
            Toggle(NSLocalizedString("Check for updates automatically", comment: ""), isOn: $automatic)
            if autoSwitch.shown {
                Toggle(NSLocalizedString("Automatically update Sill", comment: ""), isOn: autoUpdate)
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
                Toggle(NSLocalizedString("Use nightly builds", comment: ""), isOn: nightly)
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
                        Button(NSLocalizedString("Open Release Page…", comment: "")) { actions.openRelease(url) }
                    }
                    Button(NSLocalizedString("Check Now", comment: "")) { actions.checkNow() }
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
                        Button(NSLocalizedString("Cancel", comment: "")) { actions.cancel() }
                    }
                }
            }
            if let question = install.question {
                VStack(alignment: .leading, spacing: 8) {
                    Text(question)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button(install.confirmTitle ?? NSLocalizedString("Update", comment: "")) { actions.confirm() }
                        Button(NSLocalizedString("Cancel", comment: "")) { actions.cancel() }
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
                        Button(NSLocalizedString("Cancel", comment: "")) { actions.cancel() }
                    }
                }
            } else if waitingCancel {
                HStack {
                    Spacer()
                    Button(NSLocalizedString("Cancel", comment: "")) { actions.cancel() }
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
                Picker(NSLocalizedString("Frame rate limit", comment: ""), selection: $settings.config.maxFPS) {
                    Text("60 fps").tag(60)
                    Text("120 fps").tag(120)
                }
                .pickerStyle(.segmented)
                Picker(NSLocalizedString("Quality", comment: ""), selection: $settings.config.bitrate) {
                    ForEach(QualityPreset.allCases) { Text($0.macTitle).tag($0.rawValue) }
                    if QualityPreset(rawValue: settings.config.bitrate) == nil {
                        Text(QualityPreset.macTitle(forBitrate: settings.config.bitrate)).tag(settings.config.bitrate)
                    }
                }
                Picker(NSLocalizedString("Resolution", comment: ""), selection: $settings.config.captureScale) {
                    Text(NSLocalizedString("Retina", comment: "")).tag(CGFloat(2))
                    Text(NSLocalizedString("Standard", comment: "")).tag(CGFloat(1))
                }
            } footer: {
                Footnote(String(format: NSLocalizedString("Each device asks for its own screen’s rate, up to this limit. Quality is per 60 fps; a 120 fps stream gets twice as much. %1$@ Changes apply at once: the current stream restarts for a moment.", comment: ""), QualityPreset.macFastLinkNote))
            }
            // Away from home (docs/remote-bundle-plan.md §5): its own quality, which a device away
            // sets too; the menu's Quality and Resolution stay the home ones.
            Section {
                Picker(NSLocalizedString("Quality", comment: ""), selection: $settings.config.awayBitrate) {
                    ForEach(QualityPreset.allCases) { Text($0.macTitle).tag($0.rawValue) }
                    if QualityPreset(rawValue: settings.config.awayBitrate) == nil {
                        Text(QualityPreset.macTitle(forBitrate: settings.config.awayBitrate)).tag(settings.config.awayBitrate)
                    }
                }
                Picker(NSLocalizedString("Resolution", comment: ""), selection: $settings.config.awayCaptureScale) {
                    Text(NSLocalizedString("Retina", comment: "")).tag(CGFloat(2))
                    Text(NSLocalizedString("Standard", comment: "")).tag(CGFloat(1))
                }
            } header: {
                Text(NSLocalizedString("Away from home", comment: ""))
            } footer: {
                Footnote(NSLocalizedString("Sill streams at these while every connected device is away from home, through a VPN or over the internet, so a slow connection never starts at your home quality. A device away from home changes these, and never your Quality and Resolution above.", comment: "")
                         + (model.coordinator?.status.snapshot.away == true ? NSLocalizedString(" Streaming at these now.", comment: "") : ""))
            }
            Section {
                Toggle(NSLocalizedString("Prioritize encoding speed", comment: ""), isOn: $settings.config.prioritizeSpeed)
            } footer: {
                Footnote(NSLocalizedString("Lower latency when the Mac is busy, at a softer picture.", comment: ""))
            }
            // The Mac's sound (docs/audio-plan.md §6), a beta: its switch and its footnote say so. A device's
            // Settings panel turns it on and off too, for every device, and mutes it for that device alone
            // (Q8 as Noah revised it on 2026-10-27).
            Section {
                Toggle(NSLocalizedString("Send audio (beta)", comment: ""), isOn: $settings.config.sendAudio)
                if settings.config.sendAudio, let problem = model.coordinator?.status.snapshot.audio?.problem {
                    Warning(String(format: NSLocalizedString("Sill %1$@. The picture is unaffected.", comment: ""), String(describing: problem)))
                }
            } footer: {
                Footnote(NSLocalizedString("Beta. Devices play the sound of what you stream: all of the streamed window’s app, or every app for the Desktop. The Mac keeps playing it too. A connected iPhone or iPad can also turn this on or off from Sill’s settings there, and mute it for itself alone. Nothing is recorded.", comment: ""))
            }
            if let snapshot = model.coordinator?.status.snapshot, snapshot.softwareEncoder {
                Section {
                    Label(snapshot.hardwareEncoderStuck
                          ? NSLocalizedString("The hardware encoder is stuck, so streams use the software encoder: up to 60 fps at Standard resolution. Restarting the Mac fixes this.", comment: "")
                          : NSLocalizedString("The hardware encoder is busy or not answering, so streams use the software encoder: up to 60 fps at Standard resolution. Sill switches back by itself once it keeps up again.", comment: ""),
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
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
                Toggle(NSLocalizedString("Stream from a virtual display", comment: ""), isOn: $settings.config.virtualDisplay)
            } footer: {
                Footnote(NSLocalizedString("Sill moves the window you pick onto an invisible display made for your device, so it keeps updating when other windows cover it and text is drawn at your device’s scale. The window leaves this screen while it streams and comes back when you stop streaming or quit Sill.", comment: ""))
            }
            Section {
                LabeledContent(NSLocalizedString("Status", comment: "")) {
                    HStack(spacing: 8) {
                        Text(statusText(snapshot))
                            .multilineTextAlignment(.trailing)
                        if canRetry(snapshot) {
                            Button(NSLocalizedString("Try Again", comment: "")) {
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
                    LabeledContent(NSLocalizedString("Last window", comment: "")) {
                        Text(String(format: NSLocalizedString("Streamed where it is: %1$@", comment: ""), String(describing: failure))).multilineTextAlignment(.trailing)
                    }
                }
            } footer: {
                Footnote(NSLocalizedString("Uses a private macOS interface (CGVirtualDisplay). If a macOS update breaks it, Sill streams the window where it is.", comment: ""))
            }
            // The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18; HostConfig.virtualDesktop, off
            // by default): a desktop of Sill's own after this Mac's screens, its size and rate by default the device's (Noah,
            // 2026-11-18), which the person may choose instead ("allow the user to select resolution"); its status.
            VirtualDesktopSection(on: $settings.config.virtualDesktop, apps: $settings.config.virtualDesktopApps,
                                  size: $settings.config.virtualDesktopSize, hz: $settings.config.virtualDesktopHz, snapshot: snapshot,
                                  accessibility: model.permissions.accessibility,
                                  tryAgain: model.coordinator.map { c in { c.tryDisplaysAgain() } },
                                  known: settings.knownDevices)
            // A Mac with no working screen (PR #200, #61, #298): Sill's own display, on by default (Noah on #61), with a
            // switch of its own (Noah, 2026-11-18: "Anything that it would make sense to add a toggle to you should add a
            // toggle"), apart from "Stream from a virtual display", which is the windows'. A row while the display exists.
            Section {
                Toggle(NSLocalizedString("Make a display when this Mac has no screen", comment: ""), isOn: $settings.config.headlessDisplay)
                if let line = StatusText.sillDisplayLine(snapshot.sillDisplay, showing: snapshot.stream?.onSillDisplay == true) {
                    LabeledContent(NSLocalizedString("Sill’s display", comment: "")) {
                        Text(line).multilineTextAlignment(.trailing)
                    }
                }
            } header: {
                Text(NSLocalizedString("A Mac with no screen", comment: ""))
            } footer: {
                Footnote(StatusText.noScreenFootnote)
            }
        }
    }

    private func statusText(_ s: HostStatusSnapshot) -> String {
        let sr = model.permissions.screenRecording, ax = model.permissions.accessibility
        if s.virtualDisplayAPIMissing, let problem = s.virtualDisplayProblem {
            return String(format: NSLocalizedString("Not available on this version of macOS: %1$@", comment: ""), String(describing: problem))
        }
        if s.displayMakeHeld { return StatusText.displayGuardHeld }
        if !sr && !ax { return NSLocalizedString("Needs Screen Recording and Accessibility", comment: "") }
        if !ax { return NSLocalizedString("Needs Accessibility", comment: "") }
        if !sr { return NSLocalizedString("Needs Screen Recording", comment: "") }
        if let problem = s.virtualDisplayProblem { return String(format: NSLocalizedString("Off for this session: %1$@", comment: ""), String(describing: problem)) }
        return NSLocalizedString("Available", comment: "")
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
/// and a height in pixels, Retina or not, a rate of 24 to 120 Hz (none: the device's), refused with one sentence over the
/// largest budget among the devices this Mac knows (VirtualDesktopBudget), each known device's line beside it (as it is,
/// or scaled for it), and what this Mac's encoder carries of the size in use (`encoderNote`). Under the switch, Open apps on
/// the Virtual Desktop (HostConfig.virtualDesktopApps, on by default; Noah, 2026-11-29): disabled while the Virtual Desktop is
/// off, which it needs, its footnote after the section's own.
struct VirtualDesktopSection: View {
    @Binding var on: Bool
    @Binding var apps: Bool
    @Binding var size: String
    @Binding var hz: Int
    let snapshot: HostStatusSnapshot
    let accessibility: Bool
    /// The coordinator's Try Again for the guard for #380; nil without one (the previews).
    let tryAgain: (() -> Void)?
    /// The devices this Mac knows (HostSettings.knownDevices), for Custom…'s ceiling and lines.
    var known: [VirtualDesktopBudget.Device] = []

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
    init(on: Binding<Bool>, apps: Binding<Bool>, size: Binding<String>, hz: Binding<Int>, snapshot: HostStatusSnapshot,
         accessibility: Bool, tryAgain: (() -> Void)?, known: [VirtualDesktopBudget.Device] = [],
         draft: (width: String, height: String, retina: Bool, hz: String)? = nil) {
        _on = on; _apps = apps; _size = size; _hz = hz
        self.snapshot = snapshot; self.accessibility = accessibility; self.tryAgain = tryAgain; self.known = known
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
            Toggle(VirtualDesktopWords.appsMacSwitch, isOn: $apps)
                .disabled(!on)
            Picker(NSLocalizedString("Resolution", comment: ""), selection: resolution) {
                ForEach(VirtualDesktopSize.choiceIDs, id: \.self) { id in
                    Text(Self.sizeTitle(id)).tag(id)
                }
                Text(NSLocalizedString("Custom…", comment: "")).tag(Self.customTag)
            }
            if customOpen {
                customEntry
            } else {
                Picker(NSLocalizedString("Refresh Rate", comment: ""), selection: $hz) {
                    ForEach(Self.rates(including: hz), id: \.self) { hz in
                        Text(VirtualDesktopSize.rateWords(hz)).tag(hz)
                    }
                }
            }
            LabeledContent(NSLocalizedString("Status", comment: "")) {
                HStack(spacing: 8) {
                    Text(statusText).multilineTextAlignment(.trailing)
                    // The guard for #380 holds every display Sill makes: Try Again lifts it.
                    if snapshot.displayMakeHeld {
                        Button(NSLocalizedString("Try Again", comment: "")) { tryAgain?() }
                            .disabled(tryAgain == nil)
                    }
                }
            }
        } header: {
            Text(VirtualDesktopWords.displayName)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Footnote(VirtualDesktopWords.macFootnote)
                Footnote(VirtualDesktopWords.appsMacFootnote)
                Footnote(VirtualDesktopWords.pickersFootnote)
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
        LabeledContent(NSLocalizedString("Size", comment: "")) {
            HStack(spacing: 6) {
                TextField(NSLocalizedString("Width", comment: ""), text: $widthText, prompt: Text(NSLocalizedString("Width", comment: ""))).labelsHidden().frame(width: 72).multilineTextAlignment(.trailing)
                Text("×")
                TextField(NSLocalizedString("Height", comment: ""), text: $heightText, prompt: Text(NSLocalizedString("Height", comment: ""))).labelsHidden().frame(width: 72).multilineTextAlignment(.trailing)
                Text(NSLocalizedString("pixels", comment: ""))
            }
        }
        Toggle(NSLocalizedString("Retina (half as many points each way)", comment: ""), isOn: $retina)
        LabeledContent(NSLocalizedString("Refresh Rate", comment: "")) {
            HStack(spacing: 6) {
                TextField(NSLocalizedString("Device’s", comment: ""), text: $rateText, prompt: Text(NSLocalizedString("Device’s", comment: ""))).labelsHidden().frame(width: 72).multilineTextAlignment(.trailing)
                Text("Hz")
            }
        }
        let typed = entry
        LabeledContent {
            Button(NSLocalizedString("Use This Size", comment: "")) {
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
               let note = VirtualDesktopBudget.encoderNote(width: w, height: h, hz: e.hz, encoder: enc) {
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

    /// "Match the device", "Same as main display (1512 × 982)", "1920 × 1080 (Retina)".
    private static func sizeTitle(_ id: String) -> String {
        guard id == VirtualDesktopSize.mainChoice, let mode = CGDisplayCopyDisplayMode(CGMainDisplayID()), mode.width > 0,
              let main = VirtualDesktopSize.main(points: CGSize(width: mode.width, height: mode.height),
                                                 scale: max(1, Int((Double(mode.pixelWidth) / Double(mode.width)).rounded())))
        else { return VirtualDesktopSize.words(id) }
        return VirtualDesktopSize.words(id) + " (\(main.widthPt) × \(main.heightPt))"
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
        if let note = vd.note { return VirtualDesktopWords.displayNote(note) }
        if let d = snapshot.sillDisplay, d.virtualDesktop {
            return VirtualDesktopWords.status(widthPt: d.widthPt, heightPt: d.heightPt, hz: d.hz, device: d.device, shown: vd.shown)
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
                PermissionRow(title: NSLocalizedString("Screen Recording", comment: ""), allowed: permissions.screenRecording,
                              // Not "on this network": a device connected over Direct Wireless shares none.
                              explanation: NSLocalizedString("Lets Sill capture the windows you pick on your iPhone or iPad, and their sound when Send Audio is on. Nothing is recorded or saved; frames and sound go straight to your devices.", comment: ""),
                              button: model.settings.askedScreenRecording ? NSLocalizedString("Open System Settings…", comment: "") : NSLocalizedString("Allow…", comment: "")) {
                    permissions.requestScreenRecording()
                }
                PermissionRow(title: NSLocalizedString("Accessibility", comment: ""), allowed: permissions.accessibility,
                              explanation: NSLocalizedString("Lets your iPhone or iPad click, scroll and type on this Mac, and lets Sill move and size the window it streams, and move windows off the Virtual Desktop and back.", comment: ""),
                              button: model.settings.askedAccessibility ? NSLocalizedString("Open System Settings…", comment: "") : NSLocalizedString("Allow…", comment: "")) {
                    permissions.requestAccessibility()
                }
            } footer: {
                Footnote(NSLocalizedString("Access belongs to Sill itself. Access you gave Terminal for the SillHost command-line tool doesn’t carry over.", comment: ""))
            }
            if permissions.relaunchSuggested, !permissions.screenRecording {
                Section {
                    LabeledContent(NSLocalizedString("Screen Recording starts working once Sill opens again.", comment: "")) {
                        Button(permissions.canRelaunch ? "Relaunch Sill" : NSLocalizedString("Quit Sill", comment: "")) { permissions.relaunch() }
                    }
                }
            }
            if Self.networkNeedsHelp(network) {
                Section {
                    LabeledContent {
                        Button(NSLocalizedString("Open Local Network…", comment: "")) { permissions.openPrivacyPane("Privacy_LocalNetwork") }
                    } label: {
                        Text(NSLocalizedString("Local Network", comment: ""))
                        Text(NSLocalizedString("If your iPhone or iPad can’t find this Mac, allow Sill in Privacy & Security › Local Network.", comment: ""))
                    }
                }
            }
            if permissions.allGranted {
                Section {
                    Label(NSLocalizedString("You’re all set. Open Sill on your iPhone or iPad.", comment: ""), systemImage: "checkmark.seal.fill")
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

private struct PermissionRow: View {
    let title: String
    let allowed: Bool
    let explanation: String
    let button: String
    let action: () -> Void

    var body: some View {
        LabeledContent {
            if allowed {
                Label(NSLocalizedString("Allowed", comment: ""), systemImage: "checkmark.circle.fill")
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

extension QualityPreset {
    var macName: String { NSLocalizedString(name, comment: "Mac streaming quality preset") }

    var macTitle: String { "\(macName) — \(rawValue / 1_000_000) Mbps" }

    static func macTitle(forBitrate bitrate: Int) -> String {
        if let preset = QualityPreset(rawValue: bitrate) { return preset.macTitle }
        return String(format: NSLocalizedString("Custom — %1$@ Mbps", comment: ""), mbps(bitrate))
    }

    static var macFastLinkNote: String {
        String(format: NSLocalizedString("%1$@ and %2$@ need the USB cable or very fast Wi‑Fi; if the picture lags, step down.", comment: ""),
               QualityPreset.ultra.macName, QualityPreset.extreme.macName)
    }
}
