import Foundation
import Network
import CoreAudio
import AppKit
import StreamProtocol

// The laptop widgets' Mac side (kind 67, Widgets.swift): the Mac's output volume (CoreAudio, no
// permissions) and a Spotify bridge (AppleScript to the desktop app; one-time Automation prompt).
//
// Nothing asks once a second: CoreAudio says when the output or its volume changes, Spotify when what it plays does
// (SpotifyNews), each followed only while a device shows its widget. Spotify is asked by a script, a process of its
// own, once as a device begins to watch and for a new track's artwork.
//
// Threading: every state, listener and command is on `sill.widgets`; the AppleScripts run on their own serial queue so
// a slow or prompting Spotify call never blocks volume or the main actor. The notifications are registered on the main
// queue, whose run loop brings them, and hop here. The coordinator hands it decoded commands (never while locked,
// except an unsubscribe), tells it which connections said `Hello.widgets` (only those may receive state), and cleans up
// on leave.
final class WidgetHub: @unchecked Sendable {
    private let queue = DispatchQueue(label: "sill.widgets", qos: .userInitiated)
    private let spotifyQueue = DispatchQueue(label: "sill.widgets.spotify", qos: .userInitiated)
    private let sendState: (WidgetState, NWConnection) -> Void

    /// Devices whose hello said `widgets` 1 or more: only they are ever sent state.
    private var takers: [ObjectIdentifier: NWConnection] = [:]
    /// The devices that watch, and the kinds each shows.
    private var subscribers: [ObjectIdentifier: Set<String>] = [:]
    private var lastSent: [ObjectIdentifier: WidgetState] = [:]
    /// The connections ever sent any state: they may still show it, also after they stopped asking for a while.
    private var told: Set<ObjectIdentifier> = []
    private var state = WidgetState()
    private var volumeWatch: OutputWatch?
    private var spotifyWatch: SpotifyWatch?
    private var ask = SpotifyAsk()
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
            told.remove(id)
            unsubscribe(id)
        }
    }

    /// A decoded command from `connection`; the coordinator has already refused actions while locked.
    func received(_ command: WidgetCommand, from connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        queue.async { [self] in
            if command.subscribe == false { unsubscribe(id); return }
            if command.subscribe == true {
                guard takers[id] != nil else { return }
                takers[id] = connection
                subscribers[id] = command.wantedKinds
                lastSent[id] = nil
                follow()
                sendChanged()
            }
            guard !test else { return }
            if let volume = command.volume, SystemOutput.setVolume(volume) { volumeChanged() }
            if let muted = command.muted, SystemOutput.setMuted(muted) { volumeChanged() }
            if let action = command.spotify { performSpotify(action) }
        }
    }

    func quit() {
        queue.sync {
            subscribers.removeAll()
            takers.removeAll()
            lastSent.removeAll()
            told.removeAll()
            follow()
        }
    }

    // MARK: On `sill.widgets`

    private func unsubscribe(_ id: ObjectIdentifier) {
        subscribers[id] = nil
        lastSent[id] = nil
        follow()
    }

    private func watched(_ kind: String) -> Bool { !test && subscribers.values.contains { $0.contains(kind) } }

    /// Follows what a device shows and nothing else. What begins to be followed is read once; what no one watches any
    /// more is forgotten, so the next one is not shown an old song.
    private func follow() {
        if watched(Widgets.volumeKind) {
            if volumeWatch == nil {
                volumeWatch = OutputWatch(queue: queue) { [weak self] in self?.volumeChanged() }
                volumeChanged()
            }
        } else if let watch = volumeWatch {
            watch.stop()
            volumeWatch = nil
            state.volume = nil
            state.muted = nil
        }
        if watched(Widgets.spotifyKind) {
            if spotifyWatch == nil {
                spotifyWatch = SpotifyWatch(heard: { [weak self] info in self?.queue.async { self?.spotifyHeard(info) } },
                                            ran: { [weak self] running in self?.queue.async { self?.spotifyRuns(running) } })
                askSpotify()
            }
        } else if let watch = spotifyWatch {
            watch.stop()
            spotifyWatch = nil
            state.spotify = nil
        }
    }

    private func volumeChanged() {
        guard volumeWatch != nil else { return }
        (state.volume, state.muted) = SystemOutput.read()
        sendChanged()
    }

    private func spotifyHeard(_ info: [AnyHashable: Any]?) {
        guard spotifyWatch != nil else { return }
        ask.news()
        let next = SpotifyNews.after(info, was: state.spotify)
        state.spotify = next.state
        sendChanged()
        if next.ask { askSpotify() }
    }

    /// Spotify quit, or began: it takes scripts a moment after its launch, and says nothing until something plays.
    private func spotifyRuns(_ running: Bool) {
        guard spotifyWatch != nil else { return }
        ask.news()
        guard running else {
            state.spotify = SpotifyWireState(status: Widgets.spotifyNotRunning)
            sendChanged()
            return
        }
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in self?.askSpotify() }
    }

    private func askSpotify() {
        guard spotifyWatch != nil else { return }
        guard ask.ask() else { return }
        spotifyQueue.async { [weak self] in
            let answer = SpotifyBridge.state()
            guard let self else { return }
            self.queue.async {
                let answered = self.ask.answered()
                if answered == .again { self.askSpotify() }
                guard answered == .use, self.spotifyWatch != nil else { return }
                self.state.spotify = answer
                self.sendChanged()
            }
        }
    }

    /// Spotify says itself what the action changed; what it cannot say is a refusal, told here. Asked once after it too: a
    /// host without a main run loop (the CLI) hears no notification.
    private func performSpotify(_ action: String) {
        spotifyQueue.async { [weak self] in
            let problem = SpotifyBridge.action(action)
            guard let self else { return }
            self.queue.asyncAfter(deadline: .now() + (problem == nil ? 0.35 : 0)) {
                guard self.spotifyWatch != nil else { return }
                guard let problem else { self.askSpotify(); return }
                self.state.spotify = SpotifyWireState(status: problem)
                self.sendChanged()
            }
        }
    }

    private func sendChanged() {
        for (id, kinds) in subscribers {
            guard let connection = takers[id], let shown = state.news(for: kinds, last: lastSent[id], told: told.contains(id)) else { continue }
            lastSent[id] = shown
            told.insert(id)
            sendState(shown, connection)
        }
    }
}

// MARK: - What says that something changed

/// CoreAudio's word that the default output, its volume or its mute changed, on `queue`. A change of the output moves
/// the listeners to the new one. Made, stopped and called on `queue`.
private final class OutputWatch {
    private let queue: DispatchQueue
    private let changed: () -> Void
    private var device: AudioDeviceID?
    private var onDefault: AudioObjectPropertyListenerBlock?
    private var onDevice: AudioObjectPropertyListenerBlock?

    init(queue: DispatchQueue, changed: @escaping () -> Void) {
        self.queue = queue
        self.changed = changed
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.onDefault != nil else { return }
            self.follow(SystemOutput.defaultDevice())
            self.changed()
        }
        onDefault = block
        var address = SystemOutput.defaultOutput
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, block)
        follow(SystemOutput.defaultDevice())
    }

    func stop() {
        if let onDefault {
            var address = SystemOutput.defaultOutput
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, onDefault)
        }
        onDefault = nil
        follow(nil)
    }

    private func follow(_ next: AudioDeviceID?) {
        guard next != device else { return }
        if let device, let onDevice {
            for var address in SystemOutput.levels { AudioObjectRemovePropertyListenerBlock(device, &address, queue, onDevice) }
        }
        device = next
        onDevice = nil
        guard let next else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.device == next else { return }
            self.changed()
        }
        onDevice = block
        for var address in SystemOutput.levels where AudioObjectHasProperty(next, &address) {
            AudioObjectAddPropertyListenerBlock(next, &address, queue, block)
        }
    }
}

/// Spotify's own notification of what it plays, and macOS's of its launch and quit. Registered on the main queue, in the
/// order made and stopped; the callbacks come there.
private final class SpotifyWatch: @unchecked Sendable {
    /// Main queue only.
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

    init(heard: @escaping ([AnyHashable: Any]?) -> Void, ran: @escaping (Bool) -> Void) {
        DispatchQueue.main.async { [self] in
            let all = DistributedNotificationCenter.default(), workspace = NSWorkspace.shared.notificationCenter
            tokens = [(all, all.addObserver(forName: Notification.Name(SpotifyNews.notification), object: nil, queue: .main) { heard($0.userInfo) })]
            for (name, running) in [(NSWorkspace.didLaunchApplicationNotification, true), (NSWorkspace.didTerminateApplicationNotification, false)] {
                tokens.append((workspace, workspace.addObserver(forName: name, object: nil, queue: .main) { note in
                    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    if app?.bundleIdentifier == SpotifyNews.bundleID { ran(running) }
                }))
            }
        }
    }

    func stop() {
        DispatchQueue.main.async { [self] in
            for (center, token) in tokens { center.removeObserver(token) }
            tokens = []
        }
    }
}

// MARK: - System output volume (CoreAudio)

enum SystemOutput {
    static let defaultOutput = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                          mScope: kAudioObjectPropertyScopeGlobal,
                                                          mElement: kAudioObjectPropertyElementMain)
    /// What `read` reads of a device: its volume and its mute, of the whole or of its first two channels.
    static let levels: [AudioObjectPropertyAddress] = [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute].flatMap { selector in
        [kAudioObjectPropertyElementMain, 1, 2].map {
            AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: $0)
        }
    }

    static func defaultDevice() -> AudioDeviceID? {
        var address = defaultOutput
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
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

    static func state() -> SpotifyWireState {
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: SpotifyNews.bundleID) != nil else {
            return SpotifyWireState(status: Widgets.spotifyNotInstalled)
        }
        let (out, err) = osascript(SpotifyNews.stateScript, timeout: 2.5)
        return SpotifyNews.state(out: out, err: err)
    }

    /// Nil, or the status of what went wrong.
    static func action(_ action: String) -> String? {
        guard let script = SpotifyNews.script(for: action) else { return nil }
        let (out, err) = osascript(script, timeout: 2.0)
        if out.trimmingCharacters(in: .whitespacesAndNewlines) == Widgets.spotifyNotRunning { return Widgets.spotifyNotRunning }
        return SpotifyNews.problem(err)
    }
}
