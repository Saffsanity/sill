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
                    showPairingWindowToScreenSharing: $settings.showPairingWindowToScreenSharing,
                    offConsoleView: $settings.config.offConsoleView,
                    lockAfterSession: $settings.config.lockAfterSession,
                    lockSleepsDisplay: $settings.config.lockSleepsDisplay,
                    lockOnlyAfterAway: $settings.config.lockOnlyAfterAway,
                    darkenScreen: $settings.darkenScreenOn,
                    darkenOnlyAway: $settings.darkenOnlyAway,
                    darkenKeysLock: $settings.config.darkenKeysLock,
                    darkenHidesPointer: $settings.config.darkenHidesPointer,
                    darkenWait: $settings.config.darkenWait,
                    requirePairingProblem: model.requirePairingProblem,
                    privacyLock: model.coordinator?.status.snapshot.privacyLock ?? PrivacyLockStatus(),
                    accessibility: model.permissions.accessibility,
                    actions: DevicesPane.Actions(pair: { model.pairDevice() },
                                                 remove: { model.removeDevice($0) },
                                                 rename: { model.renameDevice($0, to: $1) }))
            .onAppear { model.coordinator?.lookAtDisplaysForLock() }
    }
}

/// The Devices pane (docs/home-pairing-plan.md §6.1): Require pairing; Show the pairing window to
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
    }

    let status: RemoteStatus
    @Binding var requirePairing: Bool
    /// Screen Sharing and other remote desktop apps show the pairing window (off by default).
    @Binding var showPairingWindowToScreenSharing: Bool
    /// Show this account while another user is on the screen (HostConfig.offConsoleView; docs/off-console-plan.md).
    @Binding var offConsoleView: Bool
    /// Lock this Mac when the last device leaves (HostConfig.lockAfterSession; docs/privacy-mode-plan.md, part 1), and
    /// the two switches shown under it while it is on: Turn off its display too (HostConfig.lockSleepsDisplay) and
    /// Only after a device away from home (HostConfig.lockOnlyAfterAway).
    @Binding var lockAfterSession: Bool
    @Binding var lockSleepsDisplay: Bool
    @Binding var lockOnlyAfterAway: Bool
    /// Darken this Mac's screen (HostConfig.darkenScreen; docs/privacy-mode-plan.md, part 2), and the rows shown under it
    /// while it is on: Only while a device is away from home (HostSettings.darkenOnlyAway, which the scope is made from:
    /// DarkenPolicy.scope), A key or click on this Mac locks it (HostConfig.darkenKeysLock), Hide the pointer too
    /// (HostConfig.darkenHidesPointer) and Stay dark after the last device leaves (HostConfig.darkenWait, 5 or 30 seconds).
    @Binding var darkenScreen: Bool
    @Binding var darkenOnlyAway: Bool
    @Binding var darkenKeysLock: Bool
    @Binding var darkenHidesPointer: Bool
    @Binding var darkenWait: HostConfig.DarkenWait
    /// The last Require pairing change the identity store did not keep.
    var requirePairingProblem: AppModel.RequirePairingProblem?
    /// The lock's state as the host runs it: its warning (no display to type the password at, or the last lock
    /// that failed).
    var privacyLock = PrivacyLockStatus()
    /// Sill has Accessibility (PermissionsModel): without it a key on the dark Mac goes unnoticed, so the darkening's
    /// section says so while keys lock.
    var accessibility = true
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
                Toggle(NSLocalizedString("Require pairing", comment: ""), isOn: $requirePairing)
                    .disabled(unavailable != nil)
                if let problem = unavailable {
                    Warning(String(format: NSLocalizedString("Devices can’t connect: Sill couldn’t use its key in your keychain (%1$@). Quit Sill and open it again, and choose Always Allow if the keychain asks.", comment: ""), String(describing: withoutFullStop(problem))))
                } else if let p = requirePairingProblem {
                    let reason = withoutFullStop(p.reason)
                    Warning(p.wanted
                            ? String(format: NSLocalizedString("Pairing is required until Sill quits: Sill couldn’t update the keychain (%1$@). Try again.", comment: ""), String(describing: reason))
                            : String(format: NSLocalizedString("Pairing is still required: Sill couldn’t update the keychain (%1$@). Try again.", comment: ""), String(describing: reason)))
                }
            } footer: {
                if requirePairing {
                    Footnote(NSLocalizedString("Each iPhone or iPad pairs once: over the USB cable by itself, or on Wi\u{2011}Fi with a code this Mac shows when the device asks. Everything devices send and receive is encrypted.", comment: ""))
                } else {
                    Label(NSLocalizedString("Any device on your network (or nearby, with Direct Wireless Connection on) and any app on this Mac can see and control it without pairing. Connections are still encrypted.", comment: ""),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section {
                Toggle(NSLocalizedString("Show the pairing window to screen sharing", comment: ""), isOn: $showPairingWindowToScreenSharing)
            } footer: {
                Footnote(NSLocalizedString("Turn this on to pair while you use this Mac through Screen Sharing or another remote desktop app, as you would a Mac without a display. While it’s on, anyone who can see this Mac’s screen remotely can read the code. Devices streaming this Mac never show the window.", comment: ""))
            }
            // The off-console view (docs/off-console-plan.md, issue #316): at once, no restart; the Mac's alone.
            Section {
                Toggle(NSLocalizedString("Show this account while another user is on the screen", comment: ""), isOn: $offConsoleView)
            } footer: {
                Footnote(NSLocalizedString("For a Mac you reach only through Sill. While another user, or the login window, is on this Mac’s screen, devices see this account’s own desktop and windows instead of nothing: not what the screen shows, and nothing they tap or type reaches this account until it’s back on the screen.", comment: ""))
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
                    Toggle(DarkenPolicy.Words.pointerToggle, isOn: $darkenHidesPointer)
                    Picker(DarkenPolicy.Words.waitPicker, selection: $darkenWait) {
                        ForEach(HostConfig.DarkenWait.allCases, id: \.self) { wait in
                            Text(DarkenPolicy.Words.waitChoice(wait)).tag(wait)
                        }
                    }
                }
            } footer: {
                Footnote(darkenScreen ? DarkenPolicy.Words.footnoteOn(onlyAway: darkenOnlyAway, keysLock: darkenKeysLock,
                                                                      wait: darkenWait.seconds, lock: lockAfterSession)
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
                    if let warning = privacyLock.warning {
                        Warning(warning)
                    }
                }
            } footer: {
                Footnote(lockAfterSession ? PrivacyPolicy.Words.footnoteOn(PrivacyPolicy.grace, sleeps: lockSleepsDisplay, onlyAway: lockOnlyAfterAway)
                                          : PrivacyPolicy.Words.footnoteOff)
            }
            pairedDevices
        }
    }

    private var pairedDevices: some View {
        Section {
            if let removedName {
                Text(String(format: NSLocalizedString("%1$@ can no longer connect. To use it again, pair it again.", comment: ""), String(describing: removedName)))
            }
            if let removeProblem {
                Warning(String(format: NSLocalizedString("%1$@ is still paired: Sill couldn’t update the keychain (%2$@). Try again.", comment: ""), String(describing: removeProblem.name), String(describing: withoutFullStop(removeProblem.reason))))
            }
            if unavailable != nil {
                // The trust list lives with the key: unread, not empty.
                Text(NSLocalizedString("Your paired devices show here once Sill can use its key again.", comment: "")).foregroundStyle(.secondary)
            } else if status.paired.isEmpty {
                Text(NSLocalizedString("No paired devices yet.", comment: "")).foregroundStyle(.secondary)
            }
            ForEach(status.paired) { device in
                PairedDeviceRow(device: device, now: now,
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
                                rename: { actions.rename(device.id, $0) })
            }
            Button(NSLocalizedString("Pair iPhone or iPad…", comment: "")) { actions.pair() }
                .disabled(unavailable != nil)
        } header: {
            Text(NSLocalizedString("Paired Devices", comment: ""))
        } footer: {
            Footnote(NSLocalizedString("A paired device can see and control this Mac on your network, nearby, and from afar while Remote Access is on. If one is lost, remove it here.", comment: ""))
        }
    }
}

/// One paired device: its name (double-click to rename: Return saves, Esc cancels), how it paired,
/// when and how it last connected (at home or from away), and Remove, with no confirmation since
/// it only takes access away.
struct PairedDeviceRow: View {
    let device: PairedDeviceSummary
    let now: Date?
    let remove: () -> Void
    let rename: (String) -> Void

    @State private var editing = false
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent {
            Button(NSLocalizedString("Remove", comment: ""), action: remove)
        } label: {
            if editing {
                TextField(NSLocalizedString("Name", comment: ""), text: $text)
                    .focused($focused)
                    .onSubmit {
                        rename(text)
                        editing = false
                    }
                    .onExitCommand { editing = false }
            } else {
                Text(device.name)
                    .onTapGesture(count: 2) { startEditing() }
                    .accessibilityAction(named: "Rename") { startEditing() }
            }
            Text(Self.detail(device, now: now ?? Date()))
        }
    }

    private func startEditing() {
        text = device.name
        editing = true
        focused = true
    }

    /// "Paired Sep 25 over the USB cable · last connected 2 minutes ago over Wi‑Fi", "Paired Sep 24
    /// with the QR code · last connected yesterday through Tailscale".
    static func detail(_ device: PairedDeviceSummary, now: Date) -> String {
        var out = String(format: NSLocalizedString("Paired %1$@", comment: ""), String(describing: day(device.pairedAt, now: now)))
        if let method = device.displayMethod { out += " \(method)" }
        if let seen = device.lastSeen {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            formatter.dateTimeStyle = .named
            let when = now.timeIntervalSince(seen) < 60 ? NSLocalizedString("just now", comment: "") : formatter.localizedString(for: seen, relativeTo: now)
            out += String(format: NSLocalizedString(" · last connected %1$@", comment: ""), String(describing: when))
            if let route = device.lastRoute { out += " \(route)" }
        }
        return out
    }

    static func day(_ date: Date, now: Date) -> String {
        let sameYear = Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: now)
        return sameYear ? date.formatted(.dateTime.month(.abbreviated).day()) : date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}
