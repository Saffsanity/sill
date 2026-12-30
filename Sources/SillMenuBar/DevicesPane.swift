import AppKit
import SwiftUI
import SillHostCore
import StreamProtocol

/// Settings › Devices, live: Require pairing, which the model keeps in the identity store beside
/// the trust list (never in UserDefaults), the pairing window's switch for screen sharing (in
/// UserDefaults, HostSettings), Darken this Mac's screen with its rows and Accessibility's
/// warning (the model's permissions), Lock this Mac when the last device leaves with its warning from
/// the host's status, and the paired devices from the host's status (pushed, so nothing polls), with
/// the model's actions. Opening the pane looks again at whether this Mac has a display to type its
/// password at (the lock's warning).
struct LiveDevicesPane: View {
    let model: AppModel
    @Bindable var settings: HostSettings

    var body: some View {
        DevicesPane(status: model.coordinator?.status.snapshot.remote ?? RemoteStatus(),
                    requirePairing: Binding(get: { settings.config.requirePairing }, set: { model.setRequirePairing($0) }),
                    cablePairsByItself: Binding(get: { settings.config.cablePairsByItself }, set: { model.setCablePairing($0) }),
                    showPairingWindowToScreenSharing: $settings.showPairingWindowToScreenSharing,
                    terminalPairing: $settings.terminalPairing,
                    offConsoleView: $settings.config.offConsoleView,
                    lockAfterSession: $settings.config.lockAfterSession,
                    lockSleepsDisplay: $settings.config.lockSleepsDisplay,
                    lockOnlyAfterAway: $settings.config.lockOnlyAfterAway,
                    lockWait: $settings.config.lockWait,
                    unlockByDevices: $settings.config.unlockByDevices,
                    shortcutsByDevices: $settings.config.shortcutsByDevices,
                    darkenScreen: $settings.darkenScreenOn,
                    darkenOnlyAway: $settings.darkenOnlyAway,
                    darkenKeysLock: $settings.config.darkenKeysLock,
                    darkenHidesPointer: $settings.config.darkenHidesPointer,
                    darkenWait: $settings.config.darkenWait,
                    darkenCoversDrops: $settings.config.darkenCoversDrops,
                    darkenVoiceOverLocks: $settings.config.darkenVoiceOverLocks,
                    lockNotAfterUnlockHere: $settings.config.lockNotAfterUnlockHere,
                    // Turned on, it asks for System Audio Recording (Noah, 2026-11-29).
                    darkenSilencesSpeakers: Binding(get: { settings.config.darkenSilencesSpeakers },
                                                    set: { on in
                                                        settings.config.darkenSilencesSpeakers = on
                                                        if on { model.permissions.requestSystemAudio() }
                                                    }),
                    systemAudio: model.permissions.systemAudio,
                    requirePairingProblem: model.requirePairingProblem,
                    cablePairingProblem: model.cablePairingProblem,
                    privacyLock: model.coordinator?.status.snapshot.privacyLock ?? PrivacyLockStatus(),
                    accessibility: model.permissions.accessibility,
                    connectionTest: model.coordinator?.status.snapshot.connectionTest,
                    radioLeaves: model.coordinator?.status.snapshot.radioLeaves ?? false,
                    connections: model.coordinator?.status.snapshot.connections(word: StatusText.routeWord) ?? [:],
                    actions: DevicesPane.Actions(pair: { model.pairDevice() },
                                                 remove: { model.removeDevice($0) },
                                                 rename: { model.renameDevice($0, to: $1) },
                                                 useOwnName: { model.useDeviceOwnName($0) },
                                                 testThisMac: { await model.coordinator?.testThisMac() }))
            .onAppear { model.coordinator?.lookAtDisplaysForLock() }
    }
}

/// The Devices pane (docs/home-pairing-plan.md §6.1): Require pairing; Pair over the USB cable without asking; Show the pairing window to
/// screen sharing (issue #108, PairingWindowSharing); Show this account while another user is on the
/// screen (docs/off-console-plan.md); Darken this Mac's screen (docs/privacy-mode-plan.md, part 2);
/// Lock this Mac when the last device leaves (part 1); and the devices paired with this Mac at home and
/// from afar (one trust list), each with how it paired and how it last connected, Remove, rename and
/// Pair iPhone or iPad…. Values in, actions out, so the previews can draw every state. Errors show
/// inline, never in alerts.
struct DevicesPane: View {
    struct Actions {
        var pair: () -> Void = {}
        /// Nil when the device was removed; otherwise why it is still paired.
        var remove: (String) -> String? = { _ in nil }
        var rename: (String, String) -> Void = { _, _ in }
        /// Use “‹own›”: the Mac's name for the device gone, the device's own shown again (DeviceNames.usingOwn).
        var useOwnName: (String) -> Void = { _ in }
        /// Connection Test's own: this Mac's link, router and internet (ConnectionTestSection).
        var testThisMac: () async -> ConnectionTest.Report? = { nil }
    }

    let status: RemoteStatus
    @Binding var requirePairing: Bool
    /// Pair over the USB cable without asking (CableAsk; off by default: this Mac asks on its screen).
    @Binding var cablePairsByItself: Bool
    /// Screen Sharing and other remote desktop apps show the pairing window (off by default).
    @Binding var showPairingWindowToScreenSharing: Bool
    /// `Sill --pair-code` in Terminal or over SSH shows a code after this Mac's password (TerminalPairing; on by default).
    @Binding var terminalPairing: Bool
    /// Show this account while another user is on the screen (HostConfig.offConsoleView; docs/off-console-plan.md).
    @Binding var offConsoleView: Bool
    /// Lock this Mac when the last device leaves (HostConfig.lockAfterSession; docs/privacy-mode-plan.md, part 1), and
    /// the two switches shown under it while it is on: Turn off its display too (HostConfig.lockSleepsDisplay) and
    /// Only after a device away from home (HostConfig.lockOnlyAfterAway), and Wait before locking (HostConfig.lockWait, 5
    /// or 30 seconds; Noah, 2026-12-08).
    @Binding var lockAfterSession: Bool
    @Binding var lockSleepsDisplay: Bool
    @Binding var lockOnlyAfterAway: Bool
    @Binding var lockWait: HostConfig.LockWait
    /// Let devices unlock this Mac (HostConfig.unlockByDevices; kind 51, UnlockTyping; docs/unlock-biometric-plan.md),
    /// beside the lock's switches, off by default.
    @Binding var unlockByDevices: Bool
    /// Devices Can Run Your Shortcuts (HostConfig.shortcutsByDevices; kind 67, MacKeyHub), on by default.
    @Binding var shortcutsByDevices: Bool
    /// Darken this Mac's screen (HostConfig.darkenScreen; docs/privacy-mode-plan.md, part 2), and the rows shown under it
    /// while it is on: Only while a device is away from home (HostSettings.darkenOnlyAway, which the scope is made from:
    /// DarkenPolicy.scope), A key or click on this Mac locks it (HostConfig.darkenKeysLock), Hide the pointer too
    /// (HostConfig.darkenHidesPointer) and Stay dark after the last device leaves (HostConfig.darkenWait, 5 or 30 seconds).
    @Binding var darkenScreen: Bool
    @Binding var darkenOnlyAway: Bool
    @Binding var darkenKeysLock: Bool
    @Binding var darkenHidesPointer: Bool
    @Binding var darkenWait: HostConfig.DarkenWait
    /// Run 9 of PR #400: Stay dark 30 seconds if a connection drops (HostConfig.darkenCoversDrops, shown while the wait is
    /// 5 seconds), Starting VoiceOver on this Mac locks it (HostConfig.darkenVoiceOverLocks), and under the lock, while
    /// darkening is on, Not if you unlocked it here meanwhile (HostConfig.lockNotAfterUnlockHere).
    @Binding var darkenCoversDrops: Bool
    @Binding var darkenVoiceOverLocks: Bool
    @Binding var lockNotAfterUnlockHere: Bool
    /// Run 9 (known defect 2): Silence this Mac's speakers too (HostConfig.darkenSilencesSpeakers), shown on macOS 14.2 and
    /// later, with its warning while System Audio Recording is not allowed (PermissionsModel.systemAudio).
    @Binding var darkenSilencesSpeakers: Bool
    var systemAudio: DarkenPolicy.Speakers.Access = .unavailable
    /// The last Require pairing change the identity store did not keep.
    var requirePairingProblem: AppModel.RequirePairingProblem?
    /// The same for Pair over the USB cable without asking.
    var cablePairingProblem: AppModel.RequirePairingProblem?
    /// The lock's state as the host runs it: its warning (no display to type the password at, or the last lock
    /// that failed).
    var privacyLock = PrivacyLockStatus()
    /// Sill has Accessibility (PermissionsModel): without it a key on the dark Mac goes unnoticed, so the darkening's
    /// section says so while keys lock.
    var accessibility = true
    /// The last Connection Test a device ran with this Mac.
    var connectionTest: ConnectionTestNote?
    /// This Mac's radio leaves its Wi-Fi for moments now, and a device feels it.
    var radioLeaves = false
    /// Of each paired device connected now, by its id: what its connection is (ConnectionFacts).
    var connections: [String: ConnectionFacts] = [:]
    /// This Mac's own major system version, for that line (fixed in the previews).
    var system = KeyExchange.thisSystem
    let actions: Actions
    /// "Last connected 2 minutes ago" counts from here (fixed in the previews).
    var now: Date?

    @State private var removedName: String?
    /// A Remove the keychain did not keep: the device's name and why.
    @State private var removeProblem: (name: String, reason: String)?

    /// Why devices can't connect at all: the identity (the key, the trust list) could not be used,
    /// so the home door has no listener. Nil when it works.
    private var unavailable: String? {
        if let problem = status.identityProblem { return problem }
        if case .unavailable(let why) = status.homeDoor { return why }
        return nil
    }

    var body: some View {
        Form {
            Section {
                Toggle("Require pairing", isOn: $requirePairing)
                    .disabled(unavailable != nil)
                if let problem = unavailable {
                    Warning(String(localized: "Devices can’t connect: Sill couldn’t use its key in your keychain (\(withoutFullStop(problem))). Quit Sill and open it again, and choose Always Allow if the keychain asks."))
                } else if let p = requirePairingProblem {
                    let reason = withoutFullStop(p.reason)
                    Warning(p.wanted
                            ? String(localized: "Pairing is required until Sill quits: Sill couldn’t update the keychain (\(reason)). Try again.")
                            : String(localized: "Pairing is still required: Sill couldn’t update the keychain (\(reason)). Try again."))
                }
            } footer: {
                if requirePairing {
                    Footnote(CableAsk.Words.requirePairing(byItself: cablePairsByItself))
                } else {
                    Label("Any device on your network (or nearby, with Direct Wireless Connection on) and any app on this Mac can see and control it without pairing. Connections are still encrypted.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // Pairing over the cable, asked on this Mac or by itself (CableAsk): kept with Require pairing, and nothing to
            // choose while that is off.
            Section {
                Toggle(CableAsk.Words.toggle, isOn: $cablePairsByItself)
                    .disabled(unavailable != nil || !requirePairing)
                if let p = cablePairingProblem {
                    Warning(CableAsk.Words.switchNotSaved(wanted: p.wanted, reason: withoutFullStop(p.reason)))
                }
            } footer: {
                Footnote(CableAsk.Words.footnote(byItself: cablePairsByItself))
            }
            Section {
                Toggle("Show the pairing window to screen sharing", isOn: $showPairingWindowToScreenSharing)
            } footer: {
                Footnote(String(localized: "Turn this on to pair while you use this Mac through Screen Sharing or another remote desktop app, as you would a Mac without a display. While it’s on, anyone who can see this Mac’s screen remotely can read the code. Devices streaming this Mac never show the window."))
            }
            // Pairing from the terminal (issue #180, TerminalPairing): read at each request.
            Section {
                Toggle(TerminalPairing.toggle, isOn: $terminalPairing)
            } footer: {
                Footnote(TerminalPairing.footnote)
            }
            // The off-console view (docs/off-console-plan.md, issue #316): at once, no restart; the Mac's alone.
            Section {
                Toggle("Show this account while another user is on the screen", isOn: $offConsoleView)
            } footer: {
                Footnote(String(localized: "For a Mac you reach only through Sill. While another user, or the login window, is on this Mac’s screen, devices see this account’s own desktop and windows instead of nothing: not what the screen shows, and nothing they tap or type reaches this account until it’s back on the screen."))
            }
            // Darken this Mac's screen (docs/privacy-mode-plan.md, part 2; #133, #323): at once, no restart; the Mac's
            // alone. While it is on, its two switches (the plan's open decisions 2 and 3) and Accessibility's warning, the
            // pointer's switch (open decision 14) and the wait after the last device leaves (Noah, 2026-11-24).
            Section {
                Toggle(DarkenPolicy.Words.toggle, isOn: $darkenScreen)
                if darkenScreen {
                    Toggle(DarkenPolicy.Words.awayToggle, isOn: $darkenOnlyAway)
                    Toggle(DarkenPolicy.Words.keysToggle, isOn: $darkenKeysLock)
                    if darkenKeysLock, !accessibility {
                        Warning(DarkenPolicy.Words.accessibilityWarning)
                    }
                    Toggle(DarkenPolicy.Words.voiceOverToggle, isOn: $darkenVoiceOverLocks)
                    if DarkenPolicy.Speakers.offered(systemAudio) {
                        Toggle(DarkenPolicy.Speakers.toggle, isOn: $darkenSilencesSpeakers)
                        if darkenSilencesSpeakers, let warning = DarkenPolicy.Speakers.warning(systemAudio) {
                            Warning(warning)
                        }
                    }
                    Toggle(DarkenPolicy.Words.pointerToggle, isOn: $darkenHidesPointer)
                    Picker(DarkenPolicy.Words.waitPicker, selection: $darkenWait) {
                        ForEach(HostConfig.DarkenWait.allCases, id: \.self) { wait in
                            Text(DarkenPolicy.Words.waitChoice(wait)).tag(wait)
                        }
                    }
                    if darkenWait == .short {
                        Toggle(DarkenPolicy.Words.dropsToggle, isOn: $darkenCoversDrops)
                    }
                }
            } footer: {
                Footnote(darkenScreen ? DarkenPolicy.Words.footnoteOn(onlyAway: darkenOnlyAway, keysLock: darkenKeysLock,
                                                                      wait: darkenWait.seconds, lock: lockAfterSession,
                                                                      drops: darkenCoversDrops)
                                      : DarkenPolicy.Words.footnoteOff)
            }
            // Lock this Mac when the last device leaves (docs/privacy-mode-plan.md, part 1; #283, #275): at once, no
            // restart; the Mac's alone. While it is on, its two switches (#275's display; the plan's open decision 5's
            // scope) and its warning, from the host's status.
            Section {
                Toggle(PrivacyPolicy.Words.toggle, isOn: $lockAfterSession)
                if lockAfterSession {
                    Toggle(PrivacyPolicy.Words.sleepToggle, isOn: $lockSleepsDisplay)
                    Toggle(PrivacyPolicy.Words.awayToggle, isOn: $lockOnlyAfterAway)
                    // Run 9: only with darkening on, which tells the lock each unlock.
                    if darkenScreen {
                        Toggle(PrivacyPolicy.Words.unlockHereToggle, isOn: $lockNotAfterUnlockHere)
                    }
                    // Noah, 2026-12-08: "Make it a choice of 5 or 30 like darkening has" (its footnote says a drop's 30).
                    Picker(PrivacyPolicy.Words.waitPicker, selection: $lockWait) {
                        ForEach(HostConfig.LockWait.allCases, id: \.self) { wait in
                            Text(PrivacyPolicy.Words.seconds(wait.seconds)).tag(wait)
                        }
                    }
                    if let warning = privacyLock.warning {
                        Warning(warning)
                    }
                }
            } footer: {
                Footnote(lockAfterSession ? PrivacyPolicy.Words.footnoteOn(lockWait.seconds, drop: PrivacyPolicy.grace, sleeps: lockSleepsDisplay,
                                                                           onlyAway: lockOnlyAfterAway,
                                                                           unlockHere: darkenScreen && lockNotAfterUnlockHere)
                                          : PrivacyPolicy.Words.footnoteOff)
            }
            // Let devices unlock this Mac (kind 51, docs/unlock-biometric-plan.md): at once, no restart; the Mac's alone.
            Section {
                Toggle(UnlockTyping.Words.toggle, isOn: $unlockByDevices)
            } footer: {
                Footnote(unlockByDevices ? UnlockTyping.Words.footnoteOn : UnlockTyping.Words.footnoteOff)
            }
            // Devices Can Run Your Shortcuts (kind 67, MacKeyHub): at once, no restart; the Mac's alone.
            Section {
                Toggle(MacKeyWords.shortcutsToggle, isOn: $shortcutsByDevices)
            } footer: {
                Footnote(shortcutsByDevices ? MacKeyWords.shortcutsOn : MacKeyWords.shortcutsOff)
            }
            pairedDevices
            ConnectionTestSection(last: connectionTest, testThisMac: actions.testThisMac, radioLeaves: radioLeaves, now: now)
        }
    }

    private var pairedDevices: some View {
        Section {
            if let removedName {
                Text("\(removedName) can no longer connect. To use it again, pair it again.")
            }
            if let removeProblem {
                Warning(String(localized: "\(removeProblem.name) is still paired: Sill couldn’t update the keychain (\(withoutFullStop(removeProblem.reason))). Try again."))
            }
            if unavailable != nil {
                // The trust list lives with the key: unread, not empty.
                Text("Your paired devices show here once Sill can use its key again.").foregroundStyle(.secondary)
            } else if status.paired.isEmpty {
                Text("No paired devices yet.").foregroundStyle(.secondary)
            }
            ForEach(status.paired) { device in
                PairedDeviceRow(device: device, now: now,
                                connection: connections[device.id], system: system,
                                remove: {
                                    // Said only once the keychain kept it: otherwise the device
                                    // would be trusted again at the next launch.
                                    if let reason = actions.remove(device.id) {
                                        removedName = nil
                                        removeProblem = (device.name, reason)
                                    } else {
                                        removedName = device.name
                                        removeProblem = nil
                                    }
                                },
                                rename: { actions.rename(device.id, $0) },
                                useOwnName: { actions.useOwnName(device.id) })
            }
            Button("Pair iPhone or iPad…") { actions.pair() }
                .disabled(unavailable != nil)
        } header: {
            Text("Paired Devices")
        } footer: {
            Footnote(String(localized: "A paired device can see and control this Mac on your network, nearby, and from afar while Remote Access is on. If one is lost, remove it here. Devices show the name they call themselves. Double-click one to call it something else on this Mac."))
        }
    }
}

/// One paired device: its name (double-click to rename: Return saves, Esc cancels), how it paired,
/// when and how it last connected (at home or from away), while it is connected whether its connection is
/// quantum-safe (ConnectionLine; a click opens the card that says what protects it, ConnectionCard;
/// docs/post-quantum-plan.md, steps 2 and 3), and Remove, with no confirmation since it only takes access away.
struct PairedDeviceRow: View {
    let device: PairedDeviceSummary
    let now: Date?
    /// While it is connected and its hellos were read: what the line and its card say.
    var connection: ConnectionFacts?
    var system = KeyExchange.thisSystem
    let remove: () -> Void
    let rename: (String) -> Void
    var useOwnName: () -> Void = {}

    @State private var editing = false
    @State private var showsConnection = false
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent {
            Button("Remove", action: remove)
        } label: {
            if editing {
                TextField("Name", text: $text)
                    .focused($focused)
                    .onSubmit {
                        rename(text)
                        editing = false
                    }
                    .onExitCommand { editing = false }
            } else {
                Text(device.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .onTapGesture(count: 2) { startEditing() }
                    .accessibilityAction(named: "Rename") { startEditing() }
                    .modifier(UseOwnNameAction(title: device.useOwnTitle, action: useOwnName))
            }
            Text(Self.detail(device, now: now ?? Date()))
            if let details = details() {
                Button { showsConnection.toggle() } label: {
                    ConnectionLine(details: details).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityLabel(details.spoken)
                .accessibilityHint(ConnectionDetails.hint)
                .popover(isPresented: $showsConnection, arrowEdge: .bottom) {
                    ConnectionCard(details: details, corner: 0)
                        .frame(width: ConnectionCard.width)
                        .background(ConnectionCard.ground.padding(-80))       // the arrow's too
                }
            }
        }
        .contextMenu {
            Button("Rename\u{2026}") { startEditing() }
            if let use = device.useOwnTitle { Button(use, action: useOwnName) }
            Button("Remove", action: remove)
        }
    }

    /// Its two dates as they stand now; the pane draws the row again only as something about the device changes.
    private func details() -> ConnectionDetails? {
        guard var facts = connection else { return nil }
        facts.pairedAt = device.pairedAt
        return ConnectionDetails(facts, side: .mac(device: device.name, kind: KeyExchange.kind(model: device.model, name: device.name)),
                                 ownSystem: system, now: now ?? Date())
    }

    private func startEditing() {
        text = device.renameField ?? device.name
        editing = true
        focused = true
    }

    /// "Paired Sep 25 over the USB cable · last connected 2 minutes ago over Wi‑Fi", "Paired Sep 24
    /// with the QR code · last connected yesterday through Tailscale".
    static func detail(_ device: PairedDeviceSummary, now: Date) -> String {
        var out = String(localized: "Paired \(day(device.pairedAt, now: now))")
        // The model where the title does not show it, and what a renamed device calls itself (docs/names-plan.md).
        if let model = device.model, !model.isEmpty, !device.name.contains(model) { out = "\(model) \u{00B7} " + out }
        if let calls = device.callsItself { out = "\(calls) \u{00B7} " + out }
        if let method = device.displayMethod { out += " \(method)" }
        if let seen = device.lastSeen {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            formatter.dateTimeStyle = .named
            let when = now.timeIntervalSince(seen) < 60 ? String(localized: "just now") : formatter.localizedString(for: seen, relativeTo: now)
            out += " · " + (device.lastRoute.map { String(localized: "last connected \(when) \($0)") } ?? String(localized: "last connected \(when)"))
        }
        return out
    }

    static func day(_ date: Date, now: Date) -> String {
        let sameYear = Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: now)
        return sameYear ? date.formatted(.dateTime.month(.abbreviated).day()) : date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

/// VoiceOver's "Use “Noah’s iPad”" beside Rename on a renamed device's name; nothing on any other.
private struct UseOwnNameAction: ViewModifier {
    let title: String?
    let action: () -> Void
    func body(content: Content) -> some View {
        if let title { content.accessibilityAction(named: title, action) } else { content }
    }
}
