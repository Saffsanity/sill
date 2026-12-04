import AppKit
import SwiftUI
import SillHostCore
import StreamProtocol

/// Settings › Remote Access, live: the host's remote status (pushed, so nothing polls) and the
/// app's settings, with the model's actions.
struct LiveRemoteAccessPane: View {
    let model: AppModel
    @Bindable var settings: HostSettings

    var body: some View {
        RemoteAccessPane(status: model.coordinator?.status.snapshot.remote ?? RemoteStatus(),
                         remoteAccess: $settings.config.remoteAccess,
                         internetAccess: $settings.config.internetAccess,
                         port: settings.config.remotePort,
                         addressName: settings.remoteAddressName,
                         actions: RemoteAccessPane.Actions(
                             setPort: { settings.config.remotePort = $0 },
                             setAddressName: { settings.remoteAddressName = $0 },
                             showDevices: { model.showSettings?(.devices) }))
    }
}

/// The Remote Access pane (docs/remote-access-plan.md §6.1): the switch, the Mac's addresses and
/// its port, how many devices are paired (the list itself is in Settings › Devices,
/// docs/home-pairing-plan.md §6.2), the internet switch, and sleep. Values in, actions out, so the
/// previews can draw every state. Errors show inline, never in alerts.
struct RemoteAccessPane: View {
    struct Actions {
        var setPort: (Int) -> Void = { _ in }
        var setAddressName: (String) -> Void = { _ in }
        /// Show Devices…: Settings on the Devices tab.
        var showDevices: () -> Void = {}
    }

    let status: RemoteStatus
    @Binding var remoteAccess: Bool
    @Binding var internetAccess: Bool
    /// The configured port (the app's is never 0).
    let port: Int
    /// The address name setting, as saved.
    let addressName: String
    let actions: Actions

    @State private var editingPort = false
    @State private var portText = ""
    @State private var portSaved = false
    @State private var nameText: String?
    @State private var nameProblem: String?

    private var available: Bool { status.identityProblem == nil }
    private var on: Bool { remoteAccess && available }

    var body: some View {
        Form {
            Section {
                Toggle(NSLocalizedString("Remote access", comment: ""), isOn: $remoteAccess)
                    .disabled(!available)
                if let problem = status.identityProblem {
                    // The system's messages end with a full stop of their own.
                    let reason = problem.hasSuffix(".") ? String(problem.dropLast()) : problem
                    Warning(String(format: NSLocalizedString("Remote access isn’t available: Sill couldn’t use the keychain (%1$@).", comment: ""), String(describing: reason)))
                }
            } footer: {
                Footnote(NSLocalizedString("Lets the iPhone and iPad you pair connect to this Mac from other networks: through a VPN such as Tailscale, or through a port you forward on your router. Sill turns away every device you haven’t paired, and encrypts everything the paired ones send and receive.", comment: ""))
            }
            if on { addresses }
            pairedDevices
            if on { internet }
            Section {
                LabeledContent {
                    Button(NSLocalizedString("Open Energy Settings…", comment: "")) { Self.openEnergySettings() }
                } label: {
                    Text(NSLocalizedString("Sleep", comment: ""))
                    Text(NSLocalizedString("This Mac can’t be reached while it’s asleep. While a device is connected from away, Sill keeps it from going to sleep by itself.", comment: ""))
                }
            }
        }
    }

    // MARK: Addresses

    @ViewBuilder private var addresses: some View {
        let rows = Self.addressRows(status.addresses)
        Section {
            switch status.listener {
            case .portInUse(let p):
                LabeledContent {
                    Button(NSLocalizedString("Change…", comment: "")) { startEditingPort() }
                } label: {
                    Warning(String(format: NSLocalizedString("Port %1$@ is in use by another app, so devices can’t reach this Mac remotely. Sill tries again every 30 seconds.", comment: ""), String(describing: p)))
                }
            case .failed(let error):
                Warning(String(format: NSLocalizedString("Remote access couldn’t start (%1$@). Sill tries again every 30 seconds.", comment: ""), String(describing: error)))
            case .off, .listening:
                EmptyView()
            }
            ForEach(rows) { row in
                LabeledContent {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(row.primary).textSelection(.enabled)
                            if !row.others.isEmpty {
                                Text(row.others.joined(separator: " · "))
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                        CopyButton(text: row.primary, spoken: String(format: NSLocalizedString("Copy the %1$@ address", comment: ""), String(describing: row.label)))
                    }
                } label: {
                    Text(row.label)
                    if row.lan {
                        Text(NSLocalizedString("This network. Use it with a VPN into your home network, such as WireGuard on your router.", comment: ""))
                    }
                }
            }
            ForEach(status.vpnDown, id: \.self) { name in
                Text(String(format: NSLocalizedString("%1$@ — Not connected", comment: ""), String(describing: name))).foregroundStyle(.secondary)
            }
            if !rows.contains(where: { $0.vpn }) && status.vpnDown.isEmpty {
                Text(NSLocalizedString("No VPN is running on this Mac. Install one such as Tailscale on this Mac and on your iPhone or iPad, or allow connections from the internet below.", comment: ""))
                    .foregroundStyle(.secondary)
            }
            portRow
        } header: {
            Text(NSLocalizedString("Addresses", comment: ""))
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(status.vpnDown, id: \.self) { name in
                    Footnote(String(format: NSLocalizedString("Your devices can’t reach this Mac through %1$@ until it connects.", comment: ""), String(describing: name)))
                }
                Footnote(NSLocalizedString("Your devices learn these when they pair and keep them current whenever they connect.", comment: ""))
            }
        }
    }

    @ViewBuilder private var portRow: some View {
        if editingPort {
            let problem = Self.portProblem(portText)
            LabeledContent(NSLocalizedString("Port", comment: "")) {
                HStack(spacing: 8) {
                    TextField(NSLocalizedString("Port", comment: ""), text: $portText)
                        .labelsHidden()
                        .frame(width: 72)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .onSubmit { savePort() }
                        .onExitCommand { editingPort = false }
                    Button(NSLocalizedString("Save", comment: "")) { savePort() }
                        .disabled(problem?.blocks ?? false)
                        .keyboardShortcut(.defaultAction)
                    Button(NSLocalizedString("Cancel", comment: "")) { editingPort = false }
                }
            }
            if let problem {
                if problem.blocks { Warning(problem.message) } else { Text(problem.message).foregroundStyle(.secondary) }
            }
        } else {
            LabeledContent(NSLocalizedString("Port", comment: "")) {
                HStack(spacing: 8) {
                    Text(String(port)).monospacedDigit().textSelection(.enabled)
                    Button(NSLocalizedString("Change…", comment: "")) { startEditingPort() }
                }
            }
            if portSaved {
                Text(NSLocalizedString("Paired devices learn the new port the next time they connect at home.", comment: "")).foregroundStyle(.secondary)
            }
        }
    }

    private func startEditingPort() {
        portText = String(port)
        portSaved = false
        editingPort = true
    }

    private func savePort() {
        if let problem = Self.portProblem(portText), problem.blocks { return }
        guard let p = Int(portText.trimmingCharacters(in: .whitespaces)) else { return }
        editingPort = false
        if p != port {
            actions.setPort(p)
            portSaved = true
        }
    }

    /// What is wrong with a port typed into the field: blocking (it cannot be saved), or only a
    /// warning. Nil when it is fine.
    static func portProblem(_ text: String) -> (message: String, blocks: Bool)? {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, t.allSatisfy({ $0.isASCII && $0.isNumber }), t.count <= 5, let p = Int(t), (1024...65535).contains(p) else {
            return (NSLocalizedString("Choose a port from 1024 to 65535.", comment: ""), true)
        }
        if p == 5000 || p == 7000 { return (String(format: NSLocalizedString("Port %1$@ belongs to AirPlay Receiver. Choose another.", comment: ""), String(describing: p)), true) }
        if p >= 49152 { return (NSLocalizedString("Ports from 49152 up can be taken by any app at any moment.", comment: ""), false) }
        return nil
    }

    // MARK: Paired devices

    /// One row: the list, Remove and Pair iPhone or iPad… are in Settings › Devices, since the same
    /// devices connect at home too.
    private var pairedDevices: some View {
        Section {
            LabeledContent(NSLocalizedString("Paired devices", comment: "")) {
                HStack(spacing: 8) {
                    Text(status.paired.isEmpty ? NSLocalizedString("None", comment: "") : "\(status.paired.count)").monospacedDigit()
                    Button(NSLocalizedString("Show Devices…", comment: "")) { actions.showDevices() }
                }
            }
        } footer: {
            Footnote(NSLocalizedString("The devices you pair in Devices can connect from afar while Remote Access is on.", comment: ""))
        }
    }

    // MARK: Internet

    private var internet: some View {
        Section {
            Toggle(NSLocalizedString("Allow connections from the internet", comment: ""), isOn: $internetAccess)
            if internetAccess {
                if let lan = status.lanAddress {
                    LabeledContent {
                        CopyButton(text: lan, spoken: NSLocalizedString("Copy this Mac’s address", comment: ""))
                    } label: {
                        Text(String(format: NSLocalizedString("Forward TCP port %1$@ on your router to this Mac (%2$@), and reserve that address for this Mac in the router’s settings.", comment: ""), String(port), lan))
                    }
                }
                routerRow
                addressNameRow
                if let v6 = status.addresses.first(where: { $0.kind == MacAddress.internet && $0.via == "IPv6" }) {
                    LabeledContent {
                        HStack(spacing: 8) {
                            Text(v6.host).textSelection(.enabled)
                            CopyButton(text: v6.host, spoken: NSLocalizedString("Copy the IPv6 address", comment: ""))
                        }
                    } label: {
                        Text("IPv6")
                        Text(NSLocalizedString("Works only if your router lets incoming IPv6 connections reach this Mac; most don’t.", comment: ""))
                    }
                }
            }
        } header: {
            Text(NSLocalizedString("Internet", comment: ""))
        } footer: {
            if internetAccess {
                Footnote(String(format: NSLocalizedString("Anyone on the internet can now reach port %1$@ and try to connect. Sill turns away every device you haven’t paired. Turning this off doesn’t close the port on your router: remove the forward there too.", comment: ""), String(describing: String(port))))
            } else {
                Footnote(NSLocalizedString("Only needed for a port forward on your router. A VPN is simpler and keeps this Mac off the open internet.", comment: ""))
            }
        }
    }

    @ViewBuilder private var routerRow: some View {
        switch status.router {
        case .off:
            EmptyView()
        case .asking:
            LabeledContent(NSLocalizedString("Router’s internet address", comment: "")) { Text(NSLocalizedString("Asking your router…", comment: "")).foregroundStyle(.secondary) }
        case .address(let a):
            LabeledContent(NSLocalizedString("Router’s internet address", comment: "")) {
                HStack(spacing: 8) {
                    Text(a).textSelection(.enabled)
                    CopyButton(text: a, spoken: NSLocalizedString("Copy the router’s internet address", comment: ""))
                }
            }
        case .carrierNAT(let a):
            LabeledContent(NSLocalizedString("Router’s internet address", comment: "")) {
                Warning(String(format: NSLocalizedString("Your internet provider shares this address among many homes (%1$@), so a port forward can’t reach this Mac. Use a VPN such as Tailscale instead.", comment: ""), String(describing: Self.masked(a))))
            }
        case .doubleNAT:
            LabeledContent(NSLocalizedString("Router’s internet address", comment: "")) {
                Warning(NSLocalizedString("Your router sits behind another router. Forward the port on both, or use a VPN.", comment: ""))
            }
        case .noAnswer:
            LabeledContent(NSLocalizedString("Router’s internet address", comment: "")) {
                Text(NSLocalizedString("Your router didn’t say. You’ll find the address in its settings.", comment: "")).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var addressNameRow: some View {
        LabeledContent {
            TextField(NSLocalizedString("Address name", comment: ""), text: Binding(get: { nameText ?? addressName }, set: { nameText = $0; nameProblem = nil }),
                      prompt: Text("home.example.net"))
                .labelsHidden()
                .frame(width: 220)
                .onSubmit { saveAddressName() }
        } label: {
            Text(NSLocalizedString("Address name (optional)", comment: ""))
            Text(NSLocalizedString("If your router has a dynamic DNS name, enter it so your devices keep finding this Mac when your internet address changes. Add :port if the router forwards a different outside port.", comment: ""))
        }
        if let nameProblem { Warning(nameProblem) }
    }

    private func saveAddressName() {
        let text = (nameText ?? addressName).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { nameProblem = nil; actions.setAddressName(""); return }
        switch AddressParser.parse(text) {
        case .success:
            nameProblem = nil
            actions.setAddressName(text)
        case .failure(.zone):
            nameProblem = NSLocalizedString("Remove the part after %: it only works on this network.", comment: "")
        case .failure:
            nameProblem = NSLocalizedString("That doesn’t look like an address. Try home.example.net, or home.example.net:17455.", comment: "")
        }
    }

    // MARK: Helpers

    /// One row per way in: the service's name, the name devices dial first (a MagicDNS name) and
    /// the addresses behind it. Internet addresses have their own section.
    struct AddressRow: Identifiable {
        var id: String { label }
        var label: String
        var primary: String
        var others: [String]
        var vpn: Bool
        var lan: Bool
    }

    static func addressRows(_ addresses: [MacAddress]) -> [AddressRow] {
        var order: [String] = []
        var byVia: [String: [MacAddress]] = [:]
        for a in addresses where a.kind != MacAddress.internet {
            if byVia[a.via] == nil { order.append(a.via) }
            byVia[a.via, default: []].append(a)
        }
        return order.compactMap { via in
            guard let list = byVia[via] else { return nil }
            let isName: (MacAddress) -> Bool = { a in
                if case .success(let p) = AddressParser.parse(a.host) { return p.kind == .name }
                return false
            }
            let sorted = list.filter(isName) + list.filter { !isName($0) }
            guard let first = sorted.first else { return nil }
            return AddressRow(label: via, primary: first.host, others: sorted.dropFirst().map(\.host),
                              vpn: list.contains { $0.kind == MacAddress.vpn },
                              lan: list.allSatisfy { $0.kind == MacAddress.lan } && via != "This Mac")
        }
    }

    /// "100.72.x.x": a shared carrier address says nothing useful beyond its first half.
    static func masked(_ address: String) -> String {
        let parts = address.split(separator: ".")
        guard parts.count == 4 else { return address }
        return "\(parts[0]).\(parts[1]).x.x"
    }

    /// Battery on a laptop, Energy on a desktop: one System Settings extension on macOS 27
    /// (/System/Library/ExtensionKit/Extensions/PowerPreferences.appex).
    static func openEnergySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Copy, then "Copied" for 1.5 s.
private struct CopyButton: View {
    let text: String
    let spoken: String
    @State private var copied = false

    var body: some View {
        Button(copied ? NSLocalizedString("Copied", comment: "") : NSLocalizedString("Copy", comment: "")) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        }
        .accessibilityLabel(copied ? NSLocalizedString("Copied", comment: "") : spoken)
    }
}
