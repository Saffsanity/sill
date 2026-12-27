import Foundation
import Network
import CoreAudio
import AppKit
import StreamProtocol

// The laptop widgets' Mac side (kind 67, Widgets.swift): the Mac's output volume (CoreAudio, no
// permissions) and a Spotify bridge (AppleScript to the desktop app; one-time Automation prompt).
//
// Threading: every state, timer and command is on `sill.widgets`; the AppleScript probes run on
// their own serial queue so a slow or prompting Spotify call never blocks volume or the main actor.
// The coordinator hands it decoded commands (never while locked, except an unsubscribe), tells it
// which connections said `Hello.widgets` (only those may receive state), and cleans up on leave.
final class WidgetHub: @unchecked Sendable {
    private let queue = DispatchQueue(label: "sill.widgets", qos: .userInitiated)
    private let spotifyQueue = DispatchQueue(label: "sill.widgets.spotify", qos: .userInitiated)
    private let sendState: (WidgetState, NWConnection) -> Void

    /// Devices whose hello said `widgets` 1 or more: only they are ever sent state.
    private var takers: [ObjectIdentifier: NWConnection] = [:]
    private var subscribers: Set<ObjectIdentifier> = []
    private var lastSent: [ObjectIdentifier: WidgetState] = [:]
    private var state = WidgetState()
    private var timer: DispatchSourceTimer?
    private var spotifyProbeInFlight = false
    private var spotifyActionPending = false
    private let test: Bool

    /// `test`: a synthetic host — no CoreAudio or AppleScript ever touches the real Mac.
    init(test: Bool, send: @escaping (WidgetState, NWConnection) -> Void) {
        self.test = test
        self.sendState = send
    }

    // MARK: From the coordinator (any queue)

    /// A device's hello said it reads widget state: remember its connection as a valid recipient.
    func hello(_ id: ObjectIdentifier, _ connection: NWConnection) {
        queue.async { [self] in takers[id] = connection }
    }

    /// A device disconnected: forget its subscription and connection.
    func clientLeft(_ id: ObjectIdentifier) {
        queue.async { [self] in
            takers[id] = nil
            subscribers.remove(id)
            lastSent[id] = nil
            updateTimer()
        }
    }

    /// A decoded command from `connection`; the coordinator has already refused actions while locked.
    func received(_ command: WidgetCommand, from connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        queue.async { [self] in
            if command.subscribe == false {
                subscribers.remove(id)
                lastSent[id] = nil
                updateTimer()
                return
            }
            if command.subscribe == true {
                guard takers[id] != nil else { return }
                takers[id] = connection
                subscribers.insert(id)
                lastSent[id] = nil
                refresh(push: true)
                updateTimer()
            }
            guard !test else { return }
            if let volume = command.volume, SystemOutput.setVolume(volume) {
                refreshVolume(push: true)
            }
            if let muted = command.muted, SystemOutput.setMuted(muted) {
                refreshVolume(push: true)
            }
            if let action = command.spotify {
                performSpotify(action)
            }
        }
    }

    func quit() {
        queue.sync {
            timer?.cancel()
            timer = nil
            subscribers.removeAll()
            takers.removeAll()
            lastSent.removeAll()
        }
    }

    // MARK: On `sill.widgets`

    private func updateTimer() {
        guard !subscribers.isEmpty, !test else {
            timer?.cancel()
            timer = nil
            return
        }
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 1, repeating: 1)
        t.setEventHandler { [weak self] in self?.refresh(push: true) }
        t.resume()
        timer = t
    }

    private func refresh(push: Bool) {
        guard !test else { return }
        refreshVolume(push: false)
        refreshSpotify()
        if push { sendChanged() }
    }

    private func refreshVolume(push: Bool) {
        let (volume, muted) = SystemOutput.read()
        if state.volume != volume || state.muted != muted {
            state.volume = volume
            state.muted = muted
            if push { sendChanged() }
        }
    }

    private func refreshSpotify() {
        guard !spotifyProbeInFlight else { return }
        spotifyProbeInFlight = true
        spotifyQueue.async { [weak self] in
            let next = SpotifyBridge.state()
            guard let self else { return }
            self.queue.async { [weak self] in
                guard let self else { return }
                self.spotifyProbeInFlight = false
                let merged = self.state.spotify != next
                if merged { self.state.spotify = next }
                if merged || self.spotifyActionPending {
                    self.spotifyActionPending = false
                    self.sendChanged()
                }
            }
        }
    }

    private func performSpotify(_ action: String) {
        spotifyActionPending = true
        spotifyQueue.async { [weak self] in
            SpotifyBridge.action(action)
            guard let self else { return }
            self.queue.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self else { return }
                self.spotifyProbeInFlight = false
                self.refresh(push: true)
            }
        }
    }

    private func sendChanged() {
        for id in subscribers {
            guard let connection = takers[id], lastSent[id] != state else { continue }
            lastSent[id] = state
            sendState(state, connection)
        }
    }
}

// MARK: - System output volume (CoreAudio)

enum SystemOutput {
    private static func defaultDevice() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    private static func has(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector, element: UInt32, scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
        return AudioObjectHasProperty(device, &address)
    }

    private static func scalar(_ device: AudioDeviceID, element: UInt32) -> Float? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func mute(_ device: AudioDeviceID, element: UInt32) -> Bool? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value != 0 : nil
    }

    private static func setScalar(_ device: AudioDeviceID, element: UInt32, _ value: Float32) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
        guard AudioObjectHasProperty(device, &address) else { return false }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return false }
        var v = value
        let size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectSetPropertyData(device, &address, 0, nil, size, &v) == noErr
    }

    private static func setMute(_ device: AudioDeviceID, element: UInt32, _ on: Bool) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
        guard AudioObjectHasProperty(device, &address) else { return false }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return false }
        var v: UInt32 = on ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectSetPropertyData(device, &address, 0, nil, size, &v) == noErr
    }

    /// The Mac's default output volume 0...1 and mute state; nil volume when it has no settable output.
    static func read() -> (volume: Double?, muted: Bool?) {
        guard let device = defaultDevice() else { return (nil, nil) }
        let main = kAudioObjectPropertyElementMain
        var volume: Float?
        if let v = scalar(device, element: main) { volume = v }
        else {
            let a = scalar(device, element: 1), b = scalar(device, element: 2)
            if let a, let b { volume = (a + b) / 2 } else { volume = a ?? b }
        }
        var muted = mute(device, element: main)
        if muted == nil { muted = mute(device, element: 1) }
        return (volume.map { Double(min(1, max(0, $0))) }, muted)
    }

    @discardableResult
    static func setVolume(_ value: Double) -> Bool {
        guard let device = defaultDevice() else { return false }
        let v = Float32(min(1, max(0, value)))
        // A muted output turns back on as the slider moves, as the system's own slider does.
        _ = setMute(device, element: kAudioObjectPropertyElementMain, false)
        _ = setMute(device, element: 1, false)
        if setScalar(device, element: kAudioObjectPropertyElementMain, v) { return true }
        let a = setScalar(device, element: 1, v)
        let b = setScalar(device, element: 2, v)
        return a || b
    }

    @discardableResult
    static func setMuted(_ on: Bool) -> Bool {
        guard let device = defaultDevice() else { return false }
        if setMute(device, element: kAudioObjectPropertyElementMain, on) { return true }
        let a = setMute(device, element: 1, on)
        let b = setMute(device, element: 2, on)
        return a || b
    }
}

// MARK: - Spotify (AppleScript to the desktop app)

enum SpotifyBridge {
    private static let bundleID = "com.spotify.client"

    private static func installed() -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    private static func running() -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }
    }

    /// Runs `osascript` synchronously with a timeout; only ever called on `sill.widgets.spotify`.
    private static func osascript(_ script: String, timeout: TimeInterval) -> (out: String, err: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        do { try process.run() } catch { return ("", "run: \(error.localizedDescription)") }
        if done.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            _ = done.wait(timeout: .now() + 0.5)
            return ("", "timeout")
        }
        let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (out, err)
    }

    private static func classify(_ err: String) -> String {
        let e = err.lowercased()
        if e.contains("timeout") || e.contains("run:") { return Widgets.spotifyUnavailable }
        if e.contains("-1743") || e.contains("not authorized") || e.contains("not allowed") || e.contains("assistive access") {
            return Widgets.spotifyPermission
        }
        if e.contains("-600") || e.contains("isn't running") || e.contains("is not running") || e.contains("application isn’t running") {
            return Widgets.spotifyNotRunning
        }
        return Widgets.spotifyUnavailable
    }

    static func state() -> SpotifyWireState {
        if !installed() { return SpotifyWireState(status: Widgets.spotifyNotInstalled) }
        if !running() { return SpotifyWireState(status: Widgets.spotifyNotRunning) }
        let script = """
        tell application "Spotify"
            if player state is playing then
                set s to "playing"
            else if player state is paused then
                set s to "paused"
            else
                set s to "stopped"
            end if
            set t to current track
            return s & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (artwork url of t)
        end tell
        """
        let (out, err) = osascript(script, timeout: 2.5)
        if !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return SpotifyWireState(status: classify(err))
        }
        let lines = out.trimmingCharacters(in: .newlines).components(separatedBy: "\n")
        let status = lines.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard [Widgets.spotifyPlaying, Widgets.spotifyPaused, Widgets.spotifyStopped].contains(status) else {
            return SpotifyWireState(status: Widgets.spotifyUnavailable)
        }
        func field(_ index: Int) -> String? {
            guard lines.count > index else { return nil }
            let s = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : s
        }
        var art = field(4)
        if let a = art, !(a.hasPrefix("https://") || a.hasPrefix("http://")) { art = nil }
        return SpotifyWireState(status: status, track: field(1), artist: field(2), album: field(3), artwork: art)
    }

    static func action(_ action: String) {
        guard running() else { return }
        let verb: String
        switch action {
        case Widgets.playPause: verb = "playpause"
        case Widgets.next: verb = "next track"
        case Widgets.previous: verb = "previous track"
        default: return
        }
        _ = osascript("tell application \"Spotify\" to \(verb)", timeout: 2.0)
    }
}
