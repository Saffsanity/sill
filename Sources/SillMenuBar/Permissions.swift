import AppKit
import ApplicationServices
import AVFoundation
import CoreGraphics
import Observation
import SillHostCore
import StreamProtocol

/// Screen Recording and Accessibility, for Sill itself, and what macOS lets it do with the clipboard
/// (`clipboardAccess`). TCC keys them to the bundle ID plus the code's designated requirement, so a
/// rebuild signed with the same Apple Development identity keeps them, and what Terminal was granted
/// for the SillHost CLI does not carry over.
///
/// Read on demand, never on a background timer: when the menu opens, once a second while the
/// Permissions pane is on screen, and when Sill becomes active; Screen Recording and Accessibility alone whenever the
/// host's status changes (a revoked Screen Recording stops the capture, which shows up here on the next read).
@MainActor @Observable
final class PermissionsModel {
    private(set) var screenRecording = CGPreflightScreenCaptureAccess()
    private(set) var accessibility = AXIsProcessTrusted()
    /// A Screen Recording request was made. A grant reaches ScreenCaptureKit only in a new
    /// process, so the pane offers Relaunch Sill (macOS itself offers Quit & Reopen).
    private(set) var relaunchSuggested = false
    /// Removable Volumes, for the Apps list's external drives and a files folder on one: its row in Settings ›
    /// Permissions (AGENT-RULES rule 16), read with the rest (RemovableVolumesAccess, which never prompts).
    private(set) var removableVolumes = RemovableVolumesAccess.read()
    /// What macOS lets Sill do with the clipboard (ClipboardPolicy.MacAccess, macOS 15.4 and later):
    /// Settings › General's clipboard section says so while it does not allow every read. Read with
    /// the rest (MacClipboard.access), which never reads the clipboard itself; `.allowed` until then.
    private(set) var clipboardAccess = ClipboardPolicy.MacAccess.allowed
    /// System Audio Recording, for Silence this Mac's speakers too (DarkenPolicy.Speakers, run 9 of PR #400): its row in
    /// Settings › Permissions on macOS 14.2 and later, read with the rest (AudioCaptureAccess, which never prompts).
    private(set) var systemAudio = AudioCaptureAccess.read()
    /// Sill's own access to cameras, which feeding Sill Camera may need (CameraExtensionPolicy.cameraRow): its row in
    /// Settings › Permissions (AGENT-RULES rule 16), read with the rest (AVCaptureDevice's status, which never prompts).
    private(set) var camera = PermissionsModel.cameraAccess()

    var allGranted: Bool { screenRecording && accessibility }

    /// Only inside Sill.app: relaunching the bare binary would open its folder instead.
    let canRelaunch = Bundle.main.bundleURL.pathExtension == "app"

    @ObservationIgnored private let settings: HostSettings
    /// Whether macOS refused Sill's last capture for want of the permission (HostStatusSnapshot.screenRecordingOff). It can while
    /// its own answer to this process is still yes: the row, the menu and the glyph then say what the devices see.
    @ObservationIgnored var captureRefused: @MainActor () -> Bool = { false }

    init(settings: HostSettings) {
        self.settings = settings
    }

    /// The two permissions the status itself shows (the menu's card and its glyph), after a change of the host's status: once
    /// a second while a device streams, so the others, each a question to a service of macOS's on the main thread, are not
    /// asked then but where they are shown (`refresh`).
    func refreshStatus() {
        MainWork.began("a look at Sill's two permissions")
        readStatus()
    }

    private func readStatus() {
        let sr = CGPreflightScreenCaptureAccess() && !captureRefused(), ax = AXIsProcessTrusted()
        if sr != screenRecording { screenRecording = sr }
        if ax != accessibility { accessibility = ax }
        if sr && ax && settings.permissionsOnboardingDismissed { settings.permissionsOnboardingDismissed = false }
    }

    func refresh() {
        MainWork.began("a look at Sill's permissions")
        readStatus()
        let volumes = RemovableVolumesAccess.read()
        if volumes != removableVolumes { removableVolumes = volumes }
        let clipboard = MacClipboard.access()
        if clipboard != clipboardAccess { clipboardAccess = clipboard }
        let audio = AudioCaptureAccess.read()
        if audio != systemAudio { systemAudio = audio }
        let cam = Self.cameraAccess()
        if cam != camera { camera = cam }
    }

    /// Allow… for Screen Recording. The first time, the system's own alert, which offers System
    /// Settings; it never appears again for this app, so later clicks open the pane directly.
    func requestScreenRecording() {
        if settings.askedScreenRecording {
            openPrivacyPane("Privacy_ScreenCapture")
        } else {
            settings.askedScreenRecording = true
            _ = MainWork.run("asking macOS for Screen Recording", mayAsk: true) { CGRequestScreenCaptureAccess() }
        }
        relaunchSuggested = true
        refresh()
    }

    /// Allow… for Accessibility: the system's alert once, then the pane. A grant takes effect at
    /// once, no relaunch.
    func requestAccessibility() {
        if settings.askedAccessibility {
            openPrivacyPane("Privacy_Accessibility")
        } else {
            settings.askedAccessibility = true
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
            _ = MainWork.run("asking macOS for Accessibility", mayAsk: true) { AXIsProcessTrustedWithOptions(options) }
        }
        refresh()
    }

    /// Allow… for System Audio Recording, and Silence this Mac's speakers too turned on: macOS's own alert while it has
    /// not asked; else (or where TCC's request is not found) Privacy & Security's System Audio Recording.
    func requestSystemAudio() {
        if systemAudio == .notAsked, AudioCaptureAccess.request({ [weak self] _ in Task { @MainActor in self?.refresh() } }) { return }
        openPrivacyPane("Privacy_AudioCapture")
    }

    /// Allow in System Settings, for the clipboard (Settings › General): Privacy & Security › Paste
    /// from Other Apps, where the person sets Sill to Allow. While macOS has not asked about Sill yet
    /// (`notAsked`), it is not listed there, so one read first has macOS ask (MacClipboard.askOnce),
    /// and the pane opens once that alert is answered.
    func allowClipboard() {
        guard clipboardAccess == .notAsked else { openPrivacyPane("Privacy_Pasteboard"); return }
        MacClipboard.askOnce { [weak self] in
            Task { @MainActor in
                self?.refresh()
                self?.openPrivacyPane("Privacy_Pasteboard")
            }
        }
    }

    /// Sill's camera access as macOS says it, never asking: restricted counts as refused (System Settings shows why).
    nonisolated static func cameraAccess() -> CameraExtensionPolicy.CameraAccess {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return .allowed
        case .denied, .restricted: return .denied
        default: return .notAsked
        }
    }

    /// System Settings › Privacy & Security, at `anchor`'s pane when that link opens, else at the
    /// top of Privacy & Security.
    func openPrivacyPane(_ anchor: String? = nil) {
        let root = "x-apple.systempreferences:com.apple.preference.security"
        if let anchor, let url = URL(string: "\(root)?\(anchor)"), NSWorkspace.shared.open(url) { return }
        if let url = URL(string: root) { NSWorkspace.shared.open(url) }
    }

    /// Quits and opens Sill again, so a Screen Recording grant takes effect. A shell outlives this
    /// process, waits until it has exited, then has LaunchServices open the bundle, so Sill, not
    /// the shell, is the responsible process for its permissions. From a button or menu action
    /// only: terminate can run a modal loop (see AppDelegate).
    func relaunch() {
        if canRelaunch {
            let shell = Process()
            shell.executableURL = URL(fileURLWithPath: "/bin/sh")
            shell.arguments = ["-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$0\"",
                               Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier)]
            do { try shell.run() } catch { print("Relaunch failed: \(error.localizedDescription)") }
        }
        NSApp.terminate(nil)
    }
}
