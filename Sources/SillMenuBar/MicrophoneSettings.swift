import AppKit
import Observation
import Security
import SillHostCore
import SwiftUI

// Sill Microphone in Sill for Mac (docs/microphone-plan.md §3.2, §7, §8): the switch and its setup in Settings ›
// Streaming, its row in Settings › Permissions (AGENT-RULES rule 16), and the installer behind their buttons. Every
// word is MicrophoneSetup.Copy's.

/// Install, update, restart the sound for, or remove Sill Microphone, each only on the person's click and through
/// macOS's own administrator prompt (MicrophoneSetup's scripts, run by `osascript … with administrator privileges`
/// on a queue of its own, so the main actor, which streams, never waits for the password). Sill never sees the
/// password and keeps no right afterwards. A Cancel in macOS's prompt says nothing; a failure says so under the
/// buttons, never in an alert.
@MainActor @Observable
final class MicrophoneInstaller {
    /// What runs now (the buttons dim), and what the last one that failed said.
    private(set) var busy: MicrophoneSetup.Action?
    private(set) var failure: String?

    /// The running Sill.app and its signing team (nil: ad hoc, or no Sill.app).
    @ObservationIgnored private let app: URL? = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main.bundleURL : nil
    @ObservationIgnored private lazy var team: String? = Self.signingTeam()

    func run(_ action: MicrophoneSetup.Action) {
        guard busy == nil else { return }
        guard let app, let script = MicrophoneSetup.script(action, app: app.path, team: team) else {
            failure = MicrophoneSetup.Copy.failed(action, detail: "Only Sill.app can do this.")
            return
        }
        let prompt: String
        switch action {
        case .install: prompt = MicrophoneSetup.Copy.installPrompt
        case .remove: prompt = MicrophoneSetup.Copy.removePrompt
        case .restart: prompt = MicrophoneSetup.Copy.restartPrompt
        }
        let source = MicrophoneSetup.appleScript(script, prompt: prompt)
        busy = action
        failure = nil
        print("Microphone: \(action.rawValue) asked; macOS asks for an administrator’s password.")
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Self.runAsAdministrator(source)
            Task { @MainActor in
                self.busy = nil
                switch result {
                case .done:
                    print("Microphone: \(action.rawValue) done.")
                case .cancelled:
                    print("Microphone: \(action.rawValue) cancelled at macOS's prompt.")
                case .failed(let detail):
                    print("Microphone: \(action.rawValue) failed: \(detail)")
                    self.failure = MicrophoneSetup.Copy.failed(action, detail: detail)
                }
            }
        }
    }

    /// Sound in System Settings, where Sill Microphone shows under Input once it is set up.
    func openSoundSettings() {
        for s in ["x-apple.systempreferences:com.apple.Sound-Settings.extension?input", "x-apple.systempreferences:com.apple.preference.sound"] {
            if let url = URL(string: s), NSWorkspace.shared.open(url) { return }
        }
    }

    private enum Outcome { case done, cancelled, failed(String) }

    /// `/usr/bin/osascript` with the script on its standard input; its error -128 is the person's Cancel.
    nonisolated private static func runAsAdministrator(_ source: String) -> Outcome {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-"]
        let input = Pipe(), errors = Pipe()
        p.standardInput = input
        p.standardOutput = FileHandle.nullDevice
        p.standardError = errors
        do { try p.run() } catch { return .failed(error.localizedDescription) }
        input.fileHandleForWriting.write(Data(source.utf8))
        try? input.fileHandleForWriting.close()
        let said = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        if p.terminationStatus == 0 { return .done }
        if said.contains("-128") { return .cancelled }
        return .failed(said.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// This process's signing team, from its own signature; nil when ad hoc.
    nonisolated private static func signingTeam() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any], let team = dict[kSecCodeInfoTeamIdentifier as String] as? String,
              MicrophoneSetup.validTeam(team) else { return nil }
        return team
    }
}

/// Settings › Streaming's section, after Send audio: Use iPhone and iPad microphones (beta), off unless turned on
/// (HostConfig.deviceMicrophone), its footnote, and while it is on, what Sill Microphone needs with the button that
/// does it; Remove whenever it is installed. Plain values in, so the previews draw every state.
struct MicrophoneSection: View {
    @AppStorage("allowSkydiveVoice") private var allowSkydive = false
    @Binding var on: Bool
    let state: MicrophoneSetup.State
    var busy: MicrophoneSetup.Action?
    var failure: String?
    var run: (MicrophoneSetup.Action) -> Void = { _ in }

    var body: some View {
        Section {
            Toggle(MicrophoneSetup.Copy.switchTitle, isOn: $on)
            if on {
                Toggle("Let paired devices talk to Skydive", isOn: $allowSkydive)
                Text("Uses Control-Space and Accessibility to control Skydive. Other apps using the default input may hear the phone too.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            // While the switch is on: what Sill Microphone needs and the button that does it. Remove whenever it is
            // installed, the switch on or off, so turning the feature off never strands it in /Library.
            let main = on ? MicrophoneSetup.Copy.button(state) : nil
            if on, let line = MicrophoneSetup.Copy.line(state) {
                if state == .old { Text(line).font(.callout).foregroundStyle(.secondary) } else { Warning(line) }
            }
            if main != nil || MicrophoneSetup.Copy.removable(state) {
                HStack(spacing: 8) {
                    if let main {
                        Button(main) { run(state == .notLoaded ? .restart : .install) }
                    }
                    if MicrophoneSetup.Copy.removable(state) {
                        Button(MicrophoneSetup.Copy.remove) { run(.remove) }
                    }
                    if busy != nil { ProgressView().controlSize(.small) }
                }
                .disabled(busy != nil)
            }
            if let failure { Warning(failure) }
        } footer: {
            Footnote(MicrophoneSetup.Copy.footnote)
        }
    }
}

/// Sill Microphone's row in Settings › Permissions (AGENT-RULES rule 16), in the form of the others: its name, what
/// it is for, "Installed" or the button that installs, restarts the sound or updates it, and once installed the way
/// to Sound in System Settings, where it shows under Input. DebugHooks draws it in each state.
struct MicrophoneRow: View {
    let state: MicrophoneSetup.State
    var busy = false
    let action: () -> Void

    var body: some View {
        LabeledContent {
            if MicrophoneSetup.Copy.rowAllowed(state) {
                HStack(spacing: 6) {
                    Label(MicrophoneSetup.Copy.installed, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Button(MicrophoneSetup.Copy.rowButton(state), action: action)
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button(MicrophoneSetup.Copy.rowButton(state), action: action)
                        .disabled(busy)
                }
            }
        } label: {
            Text(MicrophoneSetup.Copy.rowTitle)
            Text(MicrophoneSetup.Copy.rowExplanation)
        }
    }
}
