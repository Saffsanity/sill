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
/// and so does the engine's configuration change, which (Sill Microphone removed, the Mac's sound restarted) stops
/// the engine and reads the state again, so the receiver starts afresh with the next sound.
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
    /// What Settings shows; read on any thread through `snapshot`.
    var onState: ((MicrophoneSetup.State, Bool?) -> Void)?
    private(set) var isDefaultInput: Bool?
    private(set) var state = MicrophoneSetup.State.unavailable
    private var feed: AudioObjectID?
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
        isDefaultInput = r.isDefaultInput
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
        let w = SillMicrophoneDevice.Watcher(queue: queue) { [weak self] in self?.reread() }
        watcher = w
        w.start()
        reread(reportInitial: true)
    }

    /// The state, the feed and the apps again; each change said.
    private func reread(reportInitial: Bool = false) {
        let r = SillMicrophoneDevice.read(app: app)
        if reportInitial || r.state != state || r.isDefaultInput != isDefaultInput {
            state = r.state
            isDefaultInput = r.isDefaultInput
            onState?(state, isDefaultInput)
        }
        if r.feed != feed {
            // Another feed device (Sill Microphone reinstalled or its server restarted): the old engine is gone.
            if running { teardown() }
            feed = r.feed
        }
        let isReady = MicrophoneSetup.ready(r.state) && r.feed != nil
        if isReady != ready { ready = isReady; onReady?(isReady) }
        if r.appUses != appUses { appUses = r.appUses; onApp?(r.appUses) }
    }

    func start() -> Bool {
        if running { return true }
        guard ready, let feed else { return false }
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        guard let unit = engine.outputNode.audioUnit else { return false }
        var device = feed
        let set = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                       &device, UInt32(MemoryLayout<AudioObjectID>.size))
        guard set == noErr else {
            print("Microphone: could not play into Sill Microphone: its feed refused (\(set)).")
            return false
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            print("Microphone: could not play into Sill Microphone: \(error.localizedDescription).")
            return false
        }
        player.play()
        if let frames = SillMicrophoneDevice.bufferFrames(feed) { ioBuffer = Double(frames) / 48_000 }
        outputLatency = engine.outputNode.presentationLatency
        configObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) {
            [weak self] _ in
            guard let self else { return }
            self.queue.async {
                // The device under it changed (removed, the sound server restarted): stop, and let the receiver
                // start again once Sill Microphone is ready.
                guard self.running else { return }
                self.teardown()
                if self.ready { self.ready = false; self.onReady?(false) }
                self.reread()
            }
        }
        self.engine = engine
        self.player = player
        running = true
        return true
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
