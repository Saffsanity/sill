import AudioToolbox
import AVFAudio
import CoreAudio
import Foundation

/// Sill.app's MicrophoneOutput (docs/microphone-plan.md §3.2, §5.3): plays a device's microphone into Sill
/// Microphone's hidden feed device, which the plug-in loops back to the Sill Microphone every app can choose. An
/// AVAudioEngine whose output unit's current device is the feed, found by its UID, never the default output, so the
/// Mac's speakers never play it; a player node fed 48 kHz mono float buffers at the playout's sample times. With no
/// feed (Sill Microphone not installed or not loaded) it plays nothing and says not ready.
///
/// Every call is on `queue` (`sill.mic`), as MicrophoneReceiver makes them; the device watcher calls back there too,
/// and so does the engine's configuration change. A switch to the feed may stop the engine once.
/// Resume it on the same feed without asking the device for a new recording.
///
/// Only Sill.app has one (StreamCoordinator, `microphoneFeed`): the plug-in takes the feed only from Sill.app's
/// bundle ID, so the CLI never says it takes microphones. Nothing here can be tried on a Mac without Sill Microphone
/// installed; it is Noah's first step (the pull request's steps).
final class SillMicrophoneFeed: MicrophoneOutput {
    private let queue: DispatchQueue
    private let app: URL?
    private(set) var ready = false
    private(set) var appUses = false
    var onReady: ((Bool) -> Void)?
    var onApp: ((Bool) -> Void)?
    var onTimelineReset: (() -> Void)?
    var onLatencyChanged: (() -> Void)?
    var onInputChange: (() -> Void)?
    /// What Settings shows; read on any thread through `snapshot`.
    var onState: ((MicrophoneSetup.State) -> Void)?
    private(set) var state = MicrophoneSetup.State.unavailable
    private var feed: AudioObjectID?
    private var recovery = MicrophoneSetup.Recovery()
    private var retryPending = false
    private var watcher: SillMicrophoneDevice.Watcher?
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var configObserver: NSObjectProtocol?
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false)!
    private(set) var running = false
    private(set) var ioBuffer = 0.010
    private(set) var outputLatency = 0.0

    init(queue: DispatchQueue, app: URL?) {
        self.queue = queue
        self.app = app
        let r = SillMicrophoneDevice.read(app: app)
        state = r.state
        ready = MicrophoneSetup.ready(r.state)
        appUses = r.appUses
        feed = r.feed
    }

    deinit {
        watcher?.stop()
        if let o = configObserver { NotificationCenter.default.removeObserver(o) }
    }

    func watch() {
        guard watcher == nil else { return }
        let w = SillMicrophoneDevice.Watcher(queue: queue) { [weak self] in
            self?.reread()
            self?.onInputChange?()
        }
        watcher = w
        w.start()
        onState?(state)
    }

    /// The state, the feed and the apps again; each change said.
    private func reread() {
        let r = SillMicrophoneDevice.read(app: app)
        if r.state != state { state = r.state; onState?(r.state) }
        if r.feed != feed {
            // Another feed device (Sill Microphone reinstalled or its server restarted): the old engine is gone.
            if running { suspendFeed() }
            feed = r.feed
        }
        let isReady = !retryPending && MicrophoneSetup.ready(r.state) && r.feed != nil
        if isReady != ready { ready = isReady; onReady?(isReady) }
        if r.appUses != appUses { appUses = r.appUses; onApp?(r.appUses) }
    }

    /// Defer the notification so an unsuccessful start cannot re-enter the
    /// receiver while it is still applying the current format.
    private func suspendFeed() {
        teardown()
        guard !retryPending else { return }
        retryPending = true
        let delay = recovery.retryDelay(at: MicrophoneClock.now())
        queue.async { [weak self] in self?.reread() }
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.retryPending = false
            self.reread()
        }
    }

    private func updateLatency(_ engine: AVAudioEngine, feed: AudioObjectID) {
        ioBuffer = Double(SillMicrophoneDevice.bufferFrames(feed) ?? 480) / 48_000
        outputLatency = engine.outputNode.presentationLatency
    }

    func start() -> Bool {
        if running { return true }
        guard ready, !retryPending, let feed else { return false }
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        defer { if !running { suspendFeed() } }
        guard let unit = engine.outputNode.audioUnit else { return false }
        var device = feed
        let set = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                       &device, UInt32(MemoryLayout<AudioObjectID>.size))
        guard set == noErr else {
            print("Microphone: could not play into Sill Microphone: its feed refused (\(set)).")
            return false
        }
        guard Self.outputDevice(engine) == feed else { return false }
        configObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) {
            [weak self, weak engine] _ in
            self?.queue.async { [weak self, weak engine] in
                guard let self, let engine, self.engine === engine else { return }
                self.configurationChanged(engine)
            }
        }
        self.engine = engine
        self.player = player
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            print("Microphone: could not play into Sill Microphone: \(error.localizedDescription).")
            return false
        }
        guard Self.outputDevice(engine) == feed else { engine.stop(); return false }
        player.play()
        updateLatency(engine, feed: feed)
        running = true
        return true
    }

    private static func outputDevice(_ engine: AVAudioEngine) -> AudioObjectID? {
        guard let unit = engine.outputNode.audioUnit else { return nil }
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
                                          kAudioUnitScope_Global, 0, &device, &size)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    /// On the microphone queue, after AVFAudio's notification has returned. Building a
    /// new engine here selects the feed again and can trigger the very same notification.
    private func configurationChanged(_ engine: AVAudioEngine) {
        let current = SillMicrophoneDevice.device(uid: MicrophoneSetup.feedUID)
        let change = MicrophoneSetup.feedChange(feed: current, output: Self.outputDevice(engine),
                                                running: engine.isRunning)
        if let current, current == feed, change != .reset, let player {
            if change == .keep && player.isPlaying {
                updateLatency(engine, feed: current)
                onLatencyChanged?()
                return
            }
            guard recovery.mayResume(at: MicrophoneClock.now()) else { suspendFeed(); return }
            do {
                // A configuration stop can leave isPlaying true but the player's clock
                // stalled. Drop queued buffers and start both timelines together.
                player.stop()
                if change == .resume {
                    engine.reset()
                    engine.prepare()
                    guard Self.outputDevice(engine) == current else { suspendFeed(); return }
                    try engine.start()
                }
                if Self.outputDevice(engine) == current {
                    updateLatency(engine, feed: current)
                    player.play()
                    onTimelineReset?()
                    return
                }
            } catch {
                print("Microphone: could not resume Sill Microphone: \(error.localizedDescription).")
            }
        }
        // The device went away, the route changed or the engine failed to resume.
        suspendFeed()
    }

    func stop() { teardown() }

    private func teardown() {
        if let o = configObserver { NotificationCenter.default.removeObserver(o) }
        configObserver = nil
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        running = false
    }

    func reading() -> (sample: Double, time: Double)? {
        guard running, let player, let node = player.lastRenderTime, node.isHostTimeValid,
              let t = player.playerTime(forNodeTime: node), t.isSampleTimeValid else { return nil }
        return (Double(t.sampleTime), AVAudioTime.seconds(forHostTime: node.hostTime))
    }

    func schedule(_ samples: [Float], at: Double?) {
        guard running, let player, !samples.isEmpty else { return }
        if let at, !(at.isFinite && abs(at) < 1e12) { return }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { p in channel.update(from: p.baseAddress!, count: samples.count) }
        let when = at.map { AVAudioTime(sampleTime: AVAudioFramePosition($0.rounded()), atRate: 48_000) }
        player.scheduleBuffer(buffer, at: when, options: [], completionHandler: nil)
    }
}
