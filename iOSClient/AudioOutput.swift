import AVFAudio
import Foundation
import QuartzCore
import SillAudio
import StreamProtocol
import UIKit

/// The Mac's sound on this device (docs/audio-plan.md §7.3, §7.4): kind 43's formats and packets in,
/// through the playout model (AudioPlayout, which decides) and the decoder (AudioDecoder), onto an
/// AVAudioPlayerNode → the main mixer → the output. Every line of Sill's runs on `queue`: the player
/// node schedules, and the real-time code is Apple's (AVAudioSourceNode's real-time block is not for
/// Swift, AVAudioSourceNode.h).
///
/// The engine runs while a format has come, sound is not muted, the app and this window's scene are
/// in the foreground (or this window's picture plays in Picture in Picture: PictureInPicturePolicy.
/// soundHeard; or its microphone goes on with Sill away, in a call) and a packet came within 10 s; the audio session (.playback, mixing with other
/// audio, so it never stops the person's music and plays with the silent switch on, as a video app
/// does) is active only while it runs, or another window's does, or Picture in Picture holds it
/// (`SharedSession`). It stops on
/// mute, in the background and at the session's end after a fade (the mixer's own ramp to the
/// player's volume 0), after 10 s without a packet (rule 10's tail has faded it), and the next
/// packet starts it again; after a silence the Mac did not send (its AudioQuiet) that packet is a
/// sound's first, and the sound waits for the engine rather than lose its start (rule 15). While the sound cannot be heard (muted, in the background, the session
/// refused during a call) nothing is decoded, and each packet still counts for the floor and the
/// cover. Interruptions, route changes, a media services reset and the engine's configuration
/// change are handled here; headphones taken out mute the sound and say so (`onRouteMuted`), as a
/// video app pauses.
///
/// In the simulator, and in a DEBUG build asked with `-SillSoundSink manual`, the engine renders in
/// manual (offline) mode instead: it never opens an output device and never activates the session, so
/// nothing can reach a speaker, the Mac's included. A timer on `queue` pulls what a real output would,
/// as the clock goes, with a stand-in IO buffer (5 ms) and output latency (10 ms), and the console says
/// where each click of the test tone was heard. DEBUG `-SillSoundVolume 0` sets the player's volume to
/// 0 besides. (`-SillSoundSink device` in a DEBUG simulator build opens the output, for a person at
/// the simulator who wants to hear it.)
///
/// Threads: the client hands everything over from the network queue (formats, packets, frames,
/// stamped there) and the main thread (mute, the session, the route); the player's completion handlers
/// return buffers to the pool under its lock; the once-a-second stats are read under `statsLock`.
final class AudioOutput {
    let queue = DispatchQueue(label: "sill.audio", qos: .userInteractive)

    /// Headphones taken out (the route's old device unavailable): the client mutes and says so. Main thread.
    var onRouteMuted: (() -> Void)?
    /// The microphone's voice engine would not start (no microphone, voice processing refused, the session's
    /// recording category refused), or its route kept changing under it (DeviceMicrophone.Restarts): the client pauses the
    /// microphone as if none were there. Main thread.
    var onMicrophoneFailed: ((String) -> Void)?
    /// The microphone's voice engine started. Main thread.
    var onMicrophoneStarted: (() -> Void)?
    /// A line about the microphone's start for the Mac's log (DeviceMicrophone.Report). Main thread.
    var onMicrophoneNote: ((String) -> Void)?

    // On `queue`.
    private var model = AudioPlayout()
    private var decoder: AudioDecoder?
    /// The epoch playing: its format, and whether this device plays its codec.
    private var playing: (epoch: Int, framesPerPacket: Int, codec: String, playable: Bool)?
    /// Each kept packet's frames (after its priming), by the model's id.
    private var kept: [Int: (left: [Float], right: [Float])] = [:]
    private var engine: SoundEngine?
    /// This window's microphone's tap while it records (MicrophoneCapture, docs/microphone-plan.md §3.5): the
    /// engine then runs in its voice mode whatever the Mac's sound does, with the tap on its input node, so iOS's
    /// voice processing takes what this engine plays, the Mac's sound included, out of what the microphone hears.
    private var micTap: ((AVAudioPCMBuffer, AVAudioTime) -> Void)?
    /// How often that engine was made again lately as the output's configuration changed (`configurationChanged`).
    private var micRestarts = DeviceMicrophone.Restarts()
    /// The voice engine's next start, while the route settles (`microphoneAgain`): meanwhile nothing plays.
    private var micNext: DispatchWorkItem?
    /// The app's session kept active, in its recording category, between one voice engine and the next.
    private var micSessionKept = false
    /// The last line that said the session was refused, until the microphone runs again.
    private var micRefusalSaid: String?
    private var muted = false
    /// The app in the foreground, and this window's scene not in the background (a second window
    /// minimized or swiped away leaves the app active): heard with both, or while this window's picture
    /// plays in Picture in Picture (issue #291; PictureInPicturePolicy.soundHeard).
    private var appForeground = true
    private var sceneForeground = true
    private var pictureInPicture = PictureInPicturePolicy.State.off
    /// This window's microphone goes on with Sill away, and the Mac's sound with it (LiveActivities.hearsMac).
    private var inCall = false
    private var heard: Bool {
        PictureInPicturePolicy.soundHeard(appForeground: appForeground, sceneForeground: sceneForeground, pip: pictureInPicture, inCall: inCall)
    }
    /// The session's connection is live (between `sessionStarted` and `sessionEnded`).
    private var sessionLive = false
    /// The engine would not start (a call, a route still settling), or an interruption stands: no start until the wait is over
    /// (`soundAgain`), the interruption ends or the app comes back.
    private var activationBlocked = false
    /// How soon a start that failed is tried again, and that moment while it is waited for.
    private var soundTries = SoundTries()
    private var soundNext: DispatchWorkItem?
    private var lastPacketAt: Double?
    /// The last packet, or the session's start before any: `idleAfter` later the engine's next start is a sound that ends
    /// a silence, when its packet starts a segment.
    private var quietSince = 0.0
    /// When this queue last finished starting or stopping an engine: a packet that came before then
    /// waited for Sill, not the link, and the floor and the cover take when it came (rule 6).
    private var engineBusyUntil = 0.0
    private var deadlineTimer: DispatchSourceTimer?
    private var secondTimer: DispatchSourceTimer?
    private var refresh = 1.0 / 60
    private var streamFPS = 60.0
    private var away = false
    /// The route's name as last read, for a route change's line.
    private var routeSeen: String?
    #if DEBUG
    private var clicks = ClickFinder()
    #endif

    /// Whether a kind 43 format came this session: until one does (Send Audio off, a Mac without
    /// sound), a video frame is not handed to `queue` at all, so a session without sound costs no hop
    /// and no sorted insert per frame. Only the stamps of the last `framesKeptBeforeFormat` frames are
    /// kept meanwhile (`framesBeforeFormat`), and the first format hands them to the model before
    /// itself, so the guard (rule 3: the sound never ahead of the picture) holds from the sound's first
    /// packet, as when every frame went to the model. Set by `format` on the network queue, cleared at
    /// a session's start and end; a move's hand-over keeps it, as it keeps the sound. Under its own lock.
    private let formatSeenLock = NSLock()
    private var formatSeen = false
    private var framesBeforeFormat: [(stamp: Double, arrival: Double)] = []
    /// About half a second of frames at 60 fps: the median the guard starts from.
    static let framesKeptBeforeFormat = 32

    // The last closed second, for the client's stats (its network queue) and the HUD.
    private let statsLock = NSLock()
    private var lastSecond: AudioPlayout.Second?
    /// Stats for Nerds (StatsOverlay): the format playing, as its message said it (codec, rate, channels); nil while
    /// none plays. Under `statsLock`.
    private var shownFormat: (codec: String, rate: Int?, channels: Int?)?
    private var lateSinceTaken = 0
    private var anyPlayed = false

    /// Idle: no packet for this long stops the engine (rule 14).
    static let idleAfter = 10.0
    /// A fading stop: the mixer's 25 ms ramp to the player's volume 0, and an IO buffer and more.
    static let fadeWait = 0.05

    /// The notification observers `init` added, removed in `deinit`: each window's client has an output
    /// of its own, and a block-based observer stays registered until it is removed.
    private var observers: [NSObjectProtocol] = []

    init(refresh: Double) {
        self.refresh = refresh
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.appForeground = false; self?.foregroundChanged() }
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.appForeground = true; self?.foregroundChanged() }
        })
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.soundFree() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
            self?.queue.async { self?.interrupted(note) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { [weak self] note in
            self?.queue.async { self?.routeChanged(note) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.servicesReset() }
        })
        // The output's format changed (a route at another rate, Bluetooth's call profile, another app
        // changing the session's rate): the engine has stopped and uninitialized itself. Never torn
        // down in the handler (Apple: it can deadlock there): on `queue`, and not kept by the hop: until 2026-12-25 the old
        // voice engine lived on until its successor had started.
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] note in
            let changed = note.object as AnyObject?
            self?.queue.async { [weak changed] in self?.configurationChanged(changed) }
        })
    }

    /// A window's client is gone (its scene discarded): its observers go, and its timers. An engine
    /// still playing goes with the output, and gives the app's session back as it goes (SoundEngine's
    /// deinit), so another window's last stop can still let the session go.
    deinit {
        let center = NotificationCenter.default
        for o in observers { center.removeObserver(o) }
        deadlineTimer?.cancel()
        secondTimer?.cancel()
        micNext?.cancel()
        soundNext?.cancel()
        letMicrophoneSession()
    }

    // MARK: - From the client

    /// A new session connection (a connect, a reconnect): nothing of the last one's sound is kept. A
    /// move's hand-over is not one. Any thread.
    func sessionStarted(away: Bool) {
        formatSeenLock.withLock { formatSeen = false; framesBeforeFormat = [] }
        queue.async { [self] in
            stopEngine(reason: nil, fade: true)
            _ = model.reset(.session)
            kept = [:]
            decoder = nil
            playing = nil
            sessionLive = true
            // A start that failed in the last session is tried again in this one, though not over an interruption that stands.
            if soundNext != nil { soundFree() }
            quietSince = CACurrentMediaTime()
            self.away = away
            model.away(away)
            statsLock.withLock { lastSecond = nil; lateSinceTaken = 0; anyPlayed = false; shownFormat = nil }
            #if DEBUG
            clicks = ClickFinder()
            #endif
        }
    }

    /// The session ended (a tear-down): the engine stops. Any thread.
    func sessionEnded() {
        formatSeenLock.withLock { formatSeen = false; framesBeforeFormat = [] }
        queue.async { [self] in
            sessionLive = false
            stopEngine(reason: nil, fade: true)
            _ = model.reset(.session)
            kept = [:]
            decoder = nil
            playing = nil
            lastPacketAt = nil
            secondTimer?.cancel()
            secondTimer = nil
            statsLock.withLock { lastSecond = nil; lateSinceTaken = 0; shownFormat = nil }
        }
    }

    /// This device's mute (the Settings panel's Mute switch): at once, locally. The Mac stops sending as it is
    /// told (DeviceTakes); what an older one goes on sending still counts for the floor and the cover. Unmuted, the
    /// sound is back with the Mac's next packets, once the engine runs: joined where it is, never held. Any thread.
    func setMuted(_ on: Bool) {
        queue.async { [self] in
            guard muted != on else { return }
            muted = on
            // Unmuting is the person asking for sound: a session refused during a call is tried again.
            if !on { soundFree(); quietSince = CACurrentMediaTime() }
            updateSilence()
            if on {
                // The microphone's voice engine runs on, silent: the Mac's sound is not decoded while muted.
                if micTap == nil { stopEngine(reason: "muted", fade: true) } else { apply(model.reset(.playback)); kept = [:] }
            } else {
                #if DEBUG
                print("audio: unmuted")
                #endif
            }
        }
    }

    /// This window's scene went to the background (`false`) or came back: with several windows the app
    /// stays active while one is hidden. Any thread.
    func setSceneForeground(_ on: Bool) {
        queue.async { [self] in
            guard sceneForeground != on else { return }
            sceneForeground = on
            foregroundChanged()
        }
    }

    /// This window's microphone goes on away from the screen (`true`), and what the Mac plays is heard with it; or no longer.
    /// Any thread.
    func setInCall(_ on: Bool) {
        queue.async { [self] in
            guard inCall != on else { return }
            let was = heard
            inCall = on
            if heard != was { foregroundChanged() }
        }
    }

    /// This window's Picture in Picture (PictureInPicture): while it plays, the sound is heard with the app
    /// in the background; paused or stopped, it is not. Any thread.
    func setPictureInPicture(_ state: PictureInPicturePolicy.State) {
        queue.async { [self] in
            guard pictureInPicture != state else { return }
            pictureInPicture = state
            #if DEBUG
            print("audio: Picture in Picture \(state.active ? (state.paused ? "paused" : "playing") : "off"): sound \(heard ? "heard" : "not heard")")
            #endif
            foregroundChanged()
        }
    }

    /// Picture in Picture's hold on the app's audio session (PictureInPicture): `.playback`, mixing with
    /// other audio, active while a window's picture is offered to Picture in Picture or shows there, so iOS
    /// finds a playback session when it decides, and never stops the person's music: one more holder beside
    /// the engines that play (`SharedSession`). Returns whether it holds the session now. Any thread:
    /// PictureInPicture calls it from a queue of its own, as activating a session can block a while.
    static func holdSessionForPictureInPicture(_ hold: Bool) -> Bool {
        if hold {
            do {
                try SharedSession.take()
                return true
            } catch {
                print("audio: Picture in Picture: the audio session: \(error.localizedDescription)")
                return false
            }
        }
        SharedSession.give()
        return false
    }

    /// The category Picture in Picture needs (`.playback`, mixing with other audio, as every engine sets it),
    /// without making the session active: set once a window's picture can go there, before AVKit's controller
    /// is made. Main thread: it takes no lock (`SharedSession.prepareCategory`).
    static func preparePictureInPictureCategory() {
        SharedSession.prepareCategory()
    }

    /// This window's microphone records (`tap`) or stops (nil): a change of mode makes the engine again, in its
    /// voice mode while the microphone records (one jump in the Mac's sound, the playout's rule 12), plainly when
    /// it stops and the Mac's sound wants it (its next packet starts it). Not in manual rendering, which has no
    /// input: there the microphone is the test tone, and the engine never knows. Any thread.
    func setMicrophone(_ tap: ((AVAudioPCMBuffer, AVAudioTime) -> Void)?) {
        queue.async { [self] in
            guard SoundEngine.sinkFromLaunchArguments == .device else { return }
            let was = micTap != nil
            micTap = tap
            guard was != (tap != nil) else { return }
            micRestarts = DeviceMicrophone.Restarts()
            cancelMicrophoneStart()
            if engine != nil { stopEngine(reason: tap != nil ? "into the microphone's voice mode" : "out of the microphone's voice mode") }
            letMicrophoneSession()
            if tap != nil { startEngine() }
        }
    }

    /// The session goes away from home or comes home (the cover's start and bounds). Any thread.
    func setAway(_ on: Bool) { queue.async { [self] in away = on; model.away(on) } }

    /// The stream's frame rate, for the guard's one frame. Any thread.
    func setStreamFPS(_ fps: Int) { queue.async { [self] in if fps > 0 { streamFPS = Double(fps); readLatencies() } } }

    /// The pings' median round trip of the last second (rule 13's threshold). Any thread.
    func rtt(median ms: Int?) { queue.async { [self] in model.rtt(median: ms.map { Double($0) / 1000 }) } }

    /// A video frame, stamped as the network queue took it (rule 3); until the session's first format
    /// (`formatSeen`) only kept here, the last `framesKeptBeforeFormat` of them.
    func frame(stamp: Double, arrival: Double) {
        let seen = formatSeenLock.withLock { () -> Bool in
            if formatSeen { return true }
            if framesBeforeFormat.count >= Self.framesKeptBeforeFormat { framesBeforeFormat.removeFirst() }
            framesBeforeFormat.append((stamp, arrival))
            return false
        }
        guard seen else { return }
        queue.async { [self] in model.frame(stamp: stamp, arrival: arrival) }
    }

    /// A kind 43 format: the session's first hands the frames kept before it to the model first.
    func format(_ f: AudioFormat) {
        let before = formatSeenLock.withLock { () -> [(stamp: Double, arrival: Double)] in
            defer { formatSeen = true; framesBeforeFormat = [] }
            return formatSeen ? [] : framesBeforeFormat
        }
        queue.async { [self] in
            for frame in before { model.frame(stamp: frame.stamp, arrival: frame.arrival) }
            receive(f)
        }
    }

    /// A kind 43 packets message and its header's stamp, as the network queue took it.
    func packets(_ p: AudioPackets, stamp: Double) {
        let came = CACurrentMediaTime()
        queue.async { [self] in receive(p, stamp: stamp, came: came) }
    }

    /// For the stats sent to the Mac once a second (`ClientStats.audioBehindMs`, `audioLate`): the last
    /// closed second's median of how far the sound trailed the picture (nil: none played in it) and the
    /// packets too late to play since the last call; nil before anything played this session. The two
    /// seconds (this queue's and the client's) are not aligned: a report carries the latest. Any thread.
    func takeSecond() -> (behindMs: Int?, late: Int)? {
        statsLock.withLock {
            guard anyPlayed else { return nil }
            defer { lateSinceTaken = 0 }
            return (lastSecond?.behindMs, lateSinceTaken)
        }
    }

    /// The last second's numbers, for the HUD. Any thread.
    var latestSecond: AudioPlayout.Second? { statsLock.withLock { lastSecond } }

    /// The format playing, for Stats for Nerds: its codec ("aac-eld"), rate and channels; nil while none plays. Any thread.
    var playingFormat: (codec: String, rate: Int?, channels: Int?)? { statsLock.withLock { shownFormat } }

    // MARK: - Formats and packets

    private func receive(_ f: AudioFormat) {
        guard sessionLive, let epoch = f.epoch, let frames = f.framesPerPacket else { return }
        let codec = f.codec ?? ""
        let cookie = f.cookie ?? Data()
        guard model.format(epoch: epoch, framesPerPacket: frames, primingFrames: f.primingFrames ?? 0, cookie: cookie) else { return }
        let playable = AudioDecoder.codecs.contains(codec) && (f.sampleRate ?? 48_000) == 48_000 && (f.channels ?? 2) == 2
        decoder = playable ? try? AudioDecoder(framesPerPacket: frames, cookie: cookie) : nil
        playing = (epoch, frames, codec, playable && decoder != nil)
        statsLock.withLock { shownFormat = playing?.playable == true ? (codec, f.sampleRate, f.channels) : nil }
        #if DEBUG
        if playable, decoder != nil {
            let what = f.app ?? (f.source == AudioFormat.sourceDesktop ? "the whole Mac" : f.source == AudioFormat.sourceTest ? "a test tone" : "?")
            print("audio: format \(codec) \(f.sampleRate ?? 0) Hz \(f.channels ?? 0) ch, \(frames) frames (priming \(f.primingFrames ?? 0)), epoch \(epoch), \(what)")
        } else {
            print("audio: cannot play \(codec.isEmpty ? "an unnamed codec" : codec)\(playable ? " (its cookie was refused)" : "")")
        }
        #endif
    }

    private func receive(_ p: AudioPackets, stamp: Double, came: Double) {
        guard sessionLive, let fmt = playing, p.epoch == fmt.epoch, fmt.playable, let decoder else { return }
        let now = CACurrentMediaTime()
        lastPacketAt = now
        let endsQuiet = p.segmentStart && now - quietSince >= Self.idleAfter
        quietSince = now
        startSecondTimer()
        if !muted, heard, !activationBlocked, engine == nil, micNext == nil {
            startEngine()
            if endsQuiet, engine != nil { model.wake() }
        }
        for (i, data) in p.packets.enumerated() {
            let now = CACurrentMediaTime()
            feedReading(now)
            let plan = model.packet(epoch: p.epoch, seq: p.seq &+ UInt32(i), stamp: stamp + Double(i * fmt.framesPerPacket) / AudioPlayout.rate,
                                    segmentStart: p.segmentStart && i == 0, arrival: came < engineBusyUntil ? came : nil, now: now)
            if plan.decode {
                if plan.resetFirst { decoder.reset() }
                let decoded = decoder.decode(data)
                if let id = plan.id {
                    let keep = fmt.framesPerPacket - plan.dropFront
                    if let (l, r) = decoded, l.count == fmt.framesPerPacket, r.count == fmt.framesPerPacket {
                        kept[id] = (Array(l.suffix(keep)), Array(r.suffix(keep)))
                    } else {
                        // Silence in its place; the decoder starts afresh at the next packet.
                        model.decodeFailed()
                        kept[id] = ([Float](repeating: 0, count: keep), [Float](repeating: 0, count: keep))
                    }
                }
            }
            apply(plan.output)
        }
        armDeadline()
    }

    /// What the model says: schedule, or forget.
    private func apply(_ out: AudioPlayout.Output) {
        for id in out.discards { kept[id] = nil }
        for s in out.schedules { schedule(s) }
        #if DEBUG
        if let j = model.takeJump() { print("audio: jump \(String(format: "%+.0f", j.by * 1000)) ms (\(j.cause.rawValue))") }
        #endif
    }

    private func schedule(_ s: AudioPlayout.Schedule) {
        guard let pcm = kept[s.id] else { return }
        defer { if s.part == .tail { kept[s.id] = nil } }
        guard let engine else { return }
        let end = min(s.offset + s.count, pcm.left.count)
        guard s.offset < end else { return }
        var l = Array(pcm.left[s.offset..<end])
        var r = Array(pcm.right[s.offset..<end])
        if s.change != 0 { AudioPlayout.change(&l, &r, by: s.change) }
        if s.fadeIn { AudioPlayout.fade(&l, in: true); AudioPlayout.fade(&r, in: true) }
        if s.fadeOut { AudioPlayout.fade(&l, in: false); AudioPlayout.fade(&r, in: false) }
        engine.schedule(left: l, right: r, at: s.at)
        #if DEBUG
        clicks.scheduled(start: s.start, frames: l.count, stamp: s.stamp + Double(s.offset) / AudioPlayout.rate)
        #endif
    }

    /// The player's timeline as the engine last rendered it.
    private func feedReading(_ now: Double) {
        guard let engine, let (sample, time) = engine.reading() else { return }
        apply(model.played(sample: sample, at: time, now: now))
    }

    // MARK: - The tail's deadline and the second

    private func armDeadline() {
        deadlineTimer?.cancel()
        deadlineTimer = nil
        guard let d = model.deadline else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + max(0, d - CACurrentMediaTime()), leeway: .nanoseconds(0))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            let now = CACurrentMediaTime()
            self.feedReading(now)
            // Its deadline as the fresh reading has it, and no later than now.
            self.apply(self.model.tick(now: max(now, self.model.deadline ?? now)))
            self.armDeadline()
        }
        t.resume()
        deadlineTimer = t
    }

    /// Once a second while sound comes: the model's second closed for the stats, the console's line,
    /// and the idle test (rule 14).
    private func startSecondTimer() {
        guard secondTimer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(20))
        t.setEventHandler { [weak self] in self?.closeSecond() }
        t.resume()
        secondTimer = t
    }

    private func closeSecond() {
        let now = CACurrentMediaTime()
        let s = model.takeSecond(now: now)
        statsLock.withLock {
            lastSecond = s
            lateSinceTaken += s.late
            if s.placed > 0 { anyPlayed = true }
        }
        #if DEBUG
        if engine != nil || s.placed > 0 || s.duplicates > 0 {
            let behind = s.behindMs.map { "\($0) ms behind the picture" } ?? "nothing played"
            print("audio: \(behind); need \(Self.ms(s.need)) (jitter \(Self.ms(s.cover))); late \(s.late); error \(s.error.map { Self.signed($0) } ?? "–"); "
                  + "frames +\(s.framesAdded) -\(s.framesDropped); jumps \(s.jumps)" + (s.duplicates > 0 ? "; duplicates \(s.duplicates)" : "")
                  + (s.joins > 0 ? "; joins \(s.joins)" : ""))
        }
        #endif
        if let last = lastPacketAt, now - last >= Self.idleAfter {
            if engine != nil, micTap == nil {
                stopEngine(reason: "idle")
                #if DEBUG
                print("audio: idle, engine off")
                #endif
            }
            secondTimer?.cancel()
            secondTimer = nil
            lastPacketAt = nil
        }
    }

    // MARK: - The engine

    private func startEngine() {
        let sink = SoundEngine.sinkFromLaunchArguments
        let made = SoundEngine(manual: sink == .manual, voice: sink == .device ? micTap : nil, queue: queue)
        switch made.start() {
        case .success:
            engine = made
            if made.voiceMode { voiceStarted(made) }
            soundTries.afresh()
            cancelSoundAgain()
            // The session is active, so whatever held it is over, though iOS may never have said so (the microphone tried
            // again after a call: DeviceMicrophone.Hold): the Mac's sound is heard again too.
            if activationBlocked { activationBlocked = false; updateSilence() }
            apply(model.reset(.playback))   // a new timeline: what waited for the last one goes
            readLatencies()
            routeSeen = made.routeName
            #if DEBUG
            // A new engine's timeline starts at sample 0: what the finder kept of the last one's goes.
            clicks = ClickFinder()
            if made.manual {
                made.onRendered = { [weak self, weak made] samples, from in
                    guard let self, let made else { return }
                    self.clicks.rendered(samples, from: from, engine: made, model: self.model)
                }
            }
            let lag = model.pictureLag(now: CACurrentMediaTime())
            let need = model.need(now: CACurrentMediaTime())
            print("audio: engine on, \(made.routeName), output \(Self.ms(made.outputLatency)), IO \(Self.ms(made.ioBuffer)), "
                  + "delay \(Self.ms(model.delay(now: CACurrentMediaTime(), lag: lag))) (need \(Self.ms(need)): jitter \(Self.ms(model.cover(now: CACurrentMediaTime()))), "
                  + "packet \(Self.ms(Double(model.framesPerPacket) / AudioPlayout.rate)), IO \(Self.ms(made.ioBuffer)), output \(Self.ms(made.outputLatency)), margin 2; "
                  + "picture \(lag.map { Self.ms($0) } ?? "none") + 1 frame \(Self.ms(1 / streamFPS)))")
            #endif
        case .failure(let reason):
            if micTap != nil {
                // The microphone's start failed, not the sound's.
                print("audio: the microphone's voice engine did not start: \(reason)")
                // A session refused at the recording's first start is a call: said at once. Anything else is tried again.
                if made.refused, micRestarts.number == 1 {
                    let line = made.report.ended(1, why: reason, again: false)
                    if line != micRefusalSaid { noteMicrophone(line) }      // once for a call, not at every look
                    micRefusalSaid = line
                    microphoneFailed(reason)
                } else {
                    microphoneAgain(reason, report: made.report)
                }
            } else {
                soundAgain(reason)
            }
        }
        engineBusyUntil = CACurrentMediaTime()
    }

    /// The sound's engine did not start: nothing starts one until SoundTries' wait is over; then the next packet does.
    private func soundAgain(_ why: String) {
        activationBlocked = true
        updateSilence()
        let wait = soundTries.failed()
        if soundTries.says { print("audio: no sound: \(why); tried again in \(wait) s") }
        let next = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.soundNext = nil
            self.activationBlocked = false
            self.updateSilence()
        }
        soundNext?.cancel()
        soundNext = next
        queue.asyncAfter(deadline: .now() + wait, execute: next)
    }

    private func cancelSoundAgain() {
        soundNext?.cancel()
        soundNext = nil
    }

    /// Something says the sound may be had again: the next packet starts it, and a failure then is a first one.
    private func soundFree() {
        soundTries.afresh()
        cancelSoundAgain()
        activationBlocked = false
        updateSilence()
    }

    /// The microphone cannot record now: its tap goes at once, so the Mac's sound's next packet starts a plain engine,
    /// unblocked, and the client hears why.
    private func microphoneFailed(_ reason: String) {
        micTap = nil
        cancelMicrophoneStart()
        letMicrophoneSession()
        DispatchQueue.main.async { [weak self] in self?.onMicrophoneFailed?(reason) }
    }

    /// The voice engine runs: the client hears so, the Mac's log what it found, and whether it gives any sound is looked at
    /// `Restarts.silentAfter` seconds on.
    private func voiceStarted(_ e: SoundEngine) {
        letMicrophoneSession()
        micRefusalSaid = nil
        let number = micRestarts.number
        noteMicrophone(e.report.started(number))
        DispatchQueue.main.async { [weak self] in self?.onMicrophoneStarted?() }
        queue.asyncAfter(deadline: .now() + DeviceMicrophone.Restarts.silentAfter) { [weak self, weak e] in
            guard let self, let e, self.engine === e, e.running, self.micTap != nil, self.micRestarts.number == number else { return }
            guard e.tapped == 0 else { self.micRestarts.heard(); return }
            // It runs and gives nothing: a new engine, the session kept.
            print("audio: the microphone's voice engine gave no sound")
            let report = e.report
            self.keepMicrophoneSession()
            self.stopEngine(reason: "no sound from the microphone")
            self.microphoneAgain("no sound in \(Int(DeviceMicrophone.Restarts.silentAfter)) s", report: report, silent: true)
        }
    }

    /// The voice engine stopped, would not start, or gave no sound: started again once the route has had time to settle, as
    /// often as DeviceMicrophone.Restarts allows; then the microphone stops and the client hears why.
    private func microphoneAgain(_ why: String, report: DeviceMicrophone.Report, silent: Bool = false) {
        cancelMicrophoneStart()
        guard micTap != nil else { return }
        let number = micRestarts.number, now = CACurrentMediaTime()
        guard let wait = silent ? micRestarts.againAfterSilence(at: now) : micRestarts.again(at: now) else {
            print("audio: the microphone stops after start \(number): \(why)")
            noteMicrophone(report.ended(number, why: why, again: false))
            stopEngine(reason: "the microphone gave up")
            microphoneFailed(why)
            return
        }
        noteMicrophone(report.ended(number, why: why, again: true))
        let next = DispatchWorkItem { [weak self] in self?.startMicrophoneAgain() }
        micNext = next
        updateSilence()
        queue.asyncAfter(deadline: .now() + wait, execute: next)
    }

    /// The next start: the engine that stopped, where it is, so that its going and another's coming never change the
    /// hardware's configuration once more; should that fail, a new one after the next wait, the session kept active.
    private func startMicrophoneAgain() {
        cancelMicrophoneStart()
        guard micTap != nil else { return }
        guard let e = engine else { startEngine(); return }
        guard !e.running else { return }
        switch e.startAgain() {
        case .success:
            apply(model.reset(.playback))
            readLatencies()
            routeSeen = e.routeName
            voiceStarted(e)
        case .failure(let reason):
            print("audio: the microphone's voice engine did not start again: \(reason)")
            let report = e.report
            keepMicrophoneSession()
            stopEngine(reason: "the microphone's engine would not start again")
            microphoneAgain(reason, report: report)
        }
        engineBusyUntil = CACurrentMediaTime()
    }

    private func cancelMicrophoneStart() {
        guard let next = micNext else { return }
        next.cancel()
        micNext = nil
        updateSilence()
    }

    /// Let go between two voice engines, the session took a Bluetooth headset back to music quality, and the next start into
    /// call quality again, a change of configuration that stopped it anew.
    private func keepMicrophoneSession() {
        if !micSessionKept { micSessionKept = SharedSession.keepRecording() }
    }

    private func letMicrophoneSession() {
        guard micSessionKept else { return }
        micSessionKept = false
        SharedSession.give(recording: true)
    }

    private func noteMicrophone(_ line: String) {
        DispatchQueue.main.async { [weak self] in self?.onMicrophoneNote?(line) }
    }

    /// Stops the engine, which lets the session go once no engine of the app plays (`SharedSession`);
    /// `fade` turns the player down first and stops the engine once the mixer has ramped it to silence.
    /// The mixer ramps a volume change linearly over 1,200 of its frames (25 ms at 48 kHz; measured in
    /// manual rendering, whatever the render's size), so a stop 20 ms in cut the sound at a fifth of its
    /// level: it waits 50 ms.
    private func stopEngine(reason: String?, fade: Bool = false) {
        deadlineTimer?.cancel()
        deadlineTimer = nil
        apply(model.reset(.playback))
        kept = [:]
        guard let e = engine else { return }
        engine = nil
        let release = { [weak self] in
            e.stop()
            self?.engineBusyUntil = CACurrentMediaTime()
        }
        if fade {
            e.turnDown()
            queue.asyncAfter(deadline: .now() + Self.fadeWait, execute: release)
        } else {
            release()
        }
        #if DEBUG
        if let reason, reason != "idle" { print("audio: engine off (\(reason))") }
        #endif
    }

    private func readLatencies() {
        guard let e = engine else { return }
        model.latency(output: e.outputLatency, io: e.ioBuffer, refresh: refresh, streamFPS: streamFPS)
    }

    private func foregroundChanged() {
        updateSilence()
        if heard { quietSince = CACurrentMediaTime() }      // the Mac's sound comes back where it is, never held
        // The microphone may go on away from Sill under its card (LiveActivities), and then the Mac's sound is heard too; for the
        // moment it starts or ends its voice engine runs on, silent, or starts again.
        if !heard, micTap != nil { apply(model.reset(.playback)); kept = [:]; return }
        if !heard {
            cancelMicrophoneStart()
            stopEngine(reason: pictureInPicture.active ? "Picture in Picture paused" : "in the background", fade: true)
            letMicrophoneSession()
        }
    }

    /// Nothing is decoded while the sound cannot be heard (§7.5): muted, in the background (unless Picture
    /// in Picture plays it), with the session refused (a call), or until the microphone's voice engine starts
    /// again. Each packet still counts for the floor and the cover, so it comes back quickly; and once it can be
    /// heard again, the decoder's state is stale, so the next packet starts it afresh (a `.playback` reset, rule 9).
    private func updateSilence() {
        let silent = muted || !heard || activationBlocked || micNext != nil
        guard silent != model.muted else { return }
        model.mute(silent)
        if !silent { apply(model.reset(.playback)) }
    }

    /// AVAudioEngineConfigurationChange: the engine has stopped and uninitialized itself, its nodes
    /// keeping their old formats. It goes, and the next packet builds one in the output's new format
    /// and reads its latencies (placed by time: one jump). Not in manual rendering, which has no output.
    private func configurationChanged(_ object: AnyObject?) {
        guard let e = engine, !e.manual, e.owns(object) else { return }
        guard micTap != nil, e.voiceMode else { stopEngine(reason: "the output's configuration changed"); return }
        // The microphone's voice engine starts again in the new configuration (its input too), the app's session active
        // meanwhile. A change heard while it waits for that start is part of the same one.
        guard e.running else { return }
        deadlineTimer?.cancel()
        deadlineTimer = nil
        apply(model.reset(.playback))
        kept = [:]
        e.halt()
        microphoneAgain("the sound's configuration changed", report: e.report)
    }

    private func interrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            // The system has stopped the engine; nothing starts it again until the interruption ends.
            activationBlocked = true
            cancelSoundAgain()
            cancelMicrophoneStart()
            updateSilence()
            stopEngine(reason: "interrupted")
            letMicrophoneSession()
            #if DEBUG
            print("audio: interrupted")
            #endif
        case .ended:
            let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map { AVAudioSession.InterruptionOptions(rawValue: $0) } ?? []
            // With "should resume" the next packet starts it; without, once the app is active again or
            // the person unmutes.
            if options.contains(.shouldResume) {
                soundFree()
            } else if soundNext == nil {
                activationBlocked = true
                updateSilence()
            }
            #if DEBUG
            print(options.contains(.shouldResume) ? "audio: resumed" : "audio: interruption over; waiting for the app to be active")
            #endif
        @unknown default:
            break
        }
    }

    private func routeChanged(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable {
            // Headphones out while the sound plays: muted here at once, as a video app pauses, and said
            // (the client keeps it). Decided from the notification, not from the engine: a configuration
            // change handled first has already let the engine go, and the next packet would start one
            // on the speaker.
            guard sessionLive, !muted, heard, lastPacketAt != nil, SoundEngine.sinkFromLaunchArguments == .device else { return }
            muted = true
            updateSilence()
            // Headphones out keep the microphone (only the sound mutes, as before it).
            if micTap == nil { stopEngine(reason: nil, fade: true) } else { apply(model.reset(.playback)); kept = [:] }
            #if DEBUG
            print("audio: muted (headphones disconnected)")
            #endif
            DispatchQueue.main.async { [weak self] in self?.onRouteMuted?() }
            return
        }
        guard let e = engine, !e.manual else { return }
        let before = (route: routeSeen ?? e.routeName, output: model.outputLatency, io: model.ioBuffer)
        readLatencies()
        routeSeen = e.routeName
        // The need follows the route's latency, whatever it is (AirPlay's can be 2 s): the output
        // latency moves the need and the ear alike, the IO buffer only the need, so the next packet is
        // placed by time. A change that moved neither (the session's own category) is nothing.
        guard e.routeName != before.route || abs(model.outputLatency - before.output) > 0.001
                || abs(model.ioBuffer - before.io) > 0.001 else { return }
        apply(model.reset(.jump))
        #if DEBUG
        let change = model.outputLatency - before.output
        print("audio: route \(before.route) → \(e.routeName) (\(change >= 0 ? "+" : "")\(Int((change * 1000).rounded())) ms)")
        #endif
    }

    private func servicesReset() {
        // Every object of the old media services is gone: the next packet builds a new engine and session.
        engine?.abandon()
        engine = nil
        cancelMicrophoneStart()
        letMicrophoneSession()
        apply(model.reset(.playback))
        kept = [:]
        #if DEBUG
        print("audio: media services were reset")
        #endif
        if micTap != nil { startEngine() }
    }

    // MARK: - Words

    static func ms(_ s: Double) -> String { "\(Int((s * 1000).rounded())) ms" }
    static func signed(_ s: Double) -> String { String(format: "%+.1f ms", s * 1000) }
}

// MARK: - The engine and its sink

/// One AVAudioEngine with its player node: rendering to the device's output (the session active), or
/// in manual rendering mode, which opens no output device (DEBUG, and every simulator build). Its
/// methods run on the output's queue; its completion handlers return buffers to the pool.
///
/// In its voice mode (`voice`, the microphone's tap; docs/microphone-plan.md §3.5) it also records: voice
/// processing on its input node (and so its output's), other apps' audio ducked as little as iOS allows, the tap
/// on its input, and the app's session in its recording category (`SharedSession`'s second need).
private final class SoundEngine {
    enum Sink { case device, manual }
    enum Started { case success, failure(String) }

    let manual: Bool
    /// The microphone's tap: the voice mode. Never in manual rendering.
    private let voice: ((AVAudioPCMBuffer, AVAudioTime) -> Void)?
    var voiceMode: Bool { voice != nil }
    private let queue: DispatchQueue
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: AudioPlayout.rate, channels: 2)!
    private let pool = BufferPool()
    private(set) var running = false
    /// This engine counts in `SharedSession` (it plays on the device, and has not stopped).
    private var holdsSession = false
    /// The app's session would not start (a call holds it).
    private(set) var refused = false
    /// The tap's buffers since the last start, counted on its thread.
    private let taps = TapCount()
    var tapped: Int { taps.count }
    /// What the voice engine's input gave at the last start, for the Mac's log.
    private var inputGives: (channels: Int, rate: Double) = (0, 0)

    // Manual rendering: the stand-in output's clock (engine sample 0 goes out at t0), and what has been
    // rendered. The player starts with the engine, so its timeline is the engine's.
    private var t0 = 0.0
    private var rendered: AVAudioFramePosition = 0
    private var renderTimer: DispatchSourceTimer?
    private var renderBuffer: AVAudioPCMBuffer?
    /// The player's own output (the left channel) and the sample it starts at, from a tap on it: the
    /// click finder's, and unaffected by the player's volume, which the mixer applies after it. On `queue`.
    var onRendered: (([Float], AVAudioFramePosition) -> Void)?
    static let standInIO = 0.005
    static let standInOutput = 0.010

    init(manual: Bool, voice: ((AVAudioPCMBuffer, AVAudioTime) -> Void)? = nil, queue: DispatchQueue) {
        self.manual = manual
        self.voice = manual ? nil : voice
        self.queue = queue
    }

    /// Freed while it played (its window's client went with its output): stopped as `stop` stops it, so
    /// the app's session is given back, or `SharedSession` would count it for good and no other window's
    /// last stop could ever let the session go. (Holding the session implies running, or halted between two
    /// starts of a voice engine: `stop` and `abandon` give it back either way.)
    deinit {
        stop()
    }

    /// Which sink: the simulator never opens an output unless a DEBUG build asks (`-SillSoundSink
    /// device`); a device opens it unless a DEBUG build asks for `manual`.
    static var sinkFromLaunchArguments: Sink {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "SillSoundSink") {
        case "manual"?: return .manual
        case "device"?: return .device
        default: break
        }
        #endif
        #if targetEnvironment(simulator)
        return .manual
        #else
        return .device
        #endif
    }

    func start() -> Started {
        engine.attach(player)
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillSoundVolume"), let v = Float(raw) { player.volume = v }
        #endif
        if manual {
            do {
                try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
            } catch {
                return .failure("manual rendering: \(error.localizedDescription)")
            }
            engine.connect(player, to: engine.mainMixerNode, format: format)
            #if DEBUG
            player.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, when in
                guard let self, let ch = buffer.floatChannelData, when.isSampleTimeValid else { return }
                let samples = Array(UnsafeBufferPointer(start: ch[0], count: Int(buffer.frameLength)))
                let from = when.sampleTime
                self.queue.async { self.onRendered?(samples, from) }
            }
            #endif
            do { try engine.start() } catch { return .failure("the engine: \(error.localizedDescription)") }
            renderBuffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096)
            if let failed = PlayerStart.play(player, on: engine) { return .failure(failed) }
            t0 = CACurrentMediaTime() + Self.standInIO
            rendered = 0
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now(), repeating: 0.005, leeway: .microseconds(500))
            t.setEventHandler { [weak self] in self?.render() }
            t.resume()
            renderTimer = t
            running = true
            return .success
        }
        do {
            try SharedSession.take(recording: voiceMode)
        } catch {
            refused = true
            return .failure(voiceMode ? "the audio session, \(Self.code(error))" : "the audio session: \(error.localizedDescription)")
        }
        if voiceMode {
            // Voice processing before anything is connected or started (AVAudioIONode.h).
            let input = engine.inputNode
            do {
                try input.setVoiceProcessingEnabled(true)
            } catch {
                SharedSession.give(recording: true)
                return .failure("voice processing, \(Self.code(error))")
            }
            input.voiceProcessingOtherAudioDuckingConfiguration = AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min)
            if let failed = installVoiceTap() {
                SharedSession.give(recording: true)
                return .failure(failed)
            }
        }
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            if voiceMode { engine.inputNode.removeTap(onBus: 0) }
            SharedSession.give(recording: voiceMode)
            return .failure(voiceMode ? "the engine, \(Self.code(error))" : "the engine: \(error.localizedDescription)")
        }
        // Never `player.play()` itself: with the hardware's change under way it would end Sill (PlayerStart).
        if let failed = PlayerStart.play(player, on: engine) {
            if voiceMode { engine.inputNode.removeTap(onBus: 0) }
            engine.stop()
            SharedSession.give(recording: voiceMode)
            return .failure(failed)
        }
        holdsSession = true
        running = true
        return .success
    }

    /// The tap on the voice engine's input as it comes out of voice processing, in the format it has now: about 100 ms a
    /// buffer, the least a tap gives. What failed, or nil.
    private func installVoiceTap() -> String? {
        guard let voice else { return nil }
        let input = engine.inputNode
        let gives = input.outputFormat(forBus: 0)
        inputGives = (Int(gives.channelCount), gives.sampleRate)
        guard gives.sampleRate > 0, gives.channelCount > 0 else { return "no microphone input" }
        taps.reset()
        let taps = self.taps
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount((gives.sampleRate * 0.1).rounded()), format: gives) { buffer, when in
            taps.add()
            voice(buffer, when)
        }
        return nil
    }

    /// The voice engine stopped where it is, to start again (`startAgain`): the app's session stays its own meanwhile.
    func halt() {
        guard running else { return }
        running = false
        #if DEBUG
        if manual { player.removeTap(onBus: 0) }
        #endif
        if voiceMode { engine.inputNode.removeTap(onBus: 0) }
        player.stop()
        engine.stop()
    }

    /// The halted voice engine again, in the configuration the hardware has now; the mixer follows the output's by itself
    /// (AVAudioEngine.h, mainMixerNode).
    func startAgain() -> Started {
        guard voiceMode, holdsSession, !running else { return .failure("not halted") }
        if let failed = installVoiceTap() { return .failure(failed) }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            engine.inputNode.removeTap(onBus: 0)
            return .failure("the engine, \(Self.code(error))")
        }
        if let failed = PlayerStart.play(player, on: engine) {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            return .failure(failed)
        }
        running = true
        return .success
    }

    /// What this start found, for the Mac's log: the kind of input, never its name.
    var report: DeviceMicrophone.Report {
        let session = AVAudioSession.sharedInstance()
        let input = session.currentRoute.inputs.first?.portType
        let kind: String?
        switch input {
        case nil: kind = nil
        case .builtInMic?: kind = "the built-in microphone"
        case .headsetMic?: kind = "a wired headset"
        case .bluetoothHFP?: kind = "a Bluetooth headset"
        case .usbAudio?: kind = "a USB microphone"
        default: kind = "another input"
        }
        return DeviceMicrophone.Report(input: kind, channels: session.inputNumberOfChannels, rate: session.sampleRate,
                                       asked: session.preferredSampleRate, engineChannels: inputGives.channels, engineRate: inputGives.rate)
    }

    private static func code(_ error: Error) -> String { "error \((error as NSError).code)" }

    /// The player down, before a stop: the mixer ramps to it over 25 ms from its next render.
    func turnDown() { player.volume = 0 }

    /// Whether a configuration change's object is this engine.
    func owns(_ object: AnyObject?) -> Bool { object === engine }

    /// Stops the player and the engine, and gives the app's session back (`SharedSession`).
    func stop() {
        renderTimer?.cancel()
        renderTimer = nil
        halt()
        giveSession()
    }

    /// The media services went away: nothing of this engine may be touched again.
    func abandon() {
        renderTimer?.cancel()
        renderTimer = nil
        running = false
        giveSession()
    }

    private func giveSession() {
        guard holdsSession else { return }
        holdsSession = false
        SharedSession.give(recording: voiceMode)
    }

    /// The player's timeline: a sample of it and the device time it goes out at.
    func reading() -> (Double, Double)? {
        guard running else { return nil }
        if manual {
            // The next sample to render goes out at t0 + its place ÷ rate.
            return (Double(rendered), t0 + Double(rendered) / AudioPlayout.rate)
        }
        guard let node = player.lastRenderTime, node.isSampleTimeValid, node.isHostTimeValid,
              let playerTime = player.playerTime(forNodeTime: node), playerTime.isSampleTimeValid else { return nil }
        return (Double(playerTime.sampleTime), AVAudioTime.seconds(forHostTime: node.hostTime))
    }

    /// The output latency as the model takes it: the session's, or the player's presentation latency
    /// downstream if more. That one includes the output's own presentation latency (AVAudioNode.h),
    /// which is what the session reports: added to it, it counted the device twice.
    var outputLatency: Double {
        manual ? Self.standInOutput : max(AVAudioSession.sharedInstance().outputLatency, player.outputPresentationLatency)
    }

    var ioBuffer: Double { manual ? Self.standInIO : AVAudioSession.sharedInstance().ioBufferDuration }

    var routeName: String {
        manual ? "manual rendering (no output device)" : AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName ?? "no output"
    }

    func schedule(left: [Float], right: [Float], at: Double?) {
        guard running, let buffer = pool.take(format: format, frames: left.count) else { return }
        let n = min(left.count, right.count, Int(buffer.frameCapacity))
        if let ch = buffer.floatChannelData, n > 0 {
            left.withUnsafeBufferPointer { ch[0].update(from: $0.baseAddress!, count: n) }
            right.withUnsafeBufferPointer { ch[1].update(from: $0.baseAddress!, count: n) }
        }
        buffer.frameLength = AVAudioFrameCount(n)
        let when = at.map { AVAudioTime(sampleTime: AVAudioFramePosition($0.rounded()), atRate: AudioPlayout.rate) }
        let pool = self.pool
        player.scheduleBuffer(buffer, at: when, options: []) { pool.give(buffer) }
    }

    /// Manual rendering: what a real output would have pulled by now, the stand-in IO buffer ahead.
    private func render() {
        guard running, let buffer = renderBuffer else { return }
        let target = AVAudioFramePosition(((CACurrentMediaTime() + Self.standInIO - t0) * AudioPlayout.rate).rounded(.down))
        while rendered < target {
            let n = AVAudioFrameCount(min(target - rendered, AVAudioFramePosition(buffer.frameCapacity)))
            guard (try? engine.renderOffline(n, to: buffer)) == .success else { return }
            rendered += AVAudioFramePosition(n)
        }
    }

    /// When an engine sample goes out (manual rendering).
    func outTime(ofEngineSample e: AVAudioFramePosition) -> Double { t0 + Double(e) / AudioPlayout.rate }
}

/// The app's one audio session, under every window's engine (each window's StreamClient has its own
/// AudioOutput) and Picture in Picture's hold (`AudioOutput.holdSessionForPictureInPicture`): active while
/// any of them plays on the device or holds it. Deactivating it stops every engine's I/O, running or not
/// (AVAudioSession.h), so it goes only when the last holder lets go. The lock is held across the session's
/// calls, so one window's deactivation never lands after another's activation.
///
/// Two needs (docs/microphone-plan.md §3.5): playing alone, `.playback` mixing with other audio, as ever; with a
/// window's microphone recording (an engine in its voice mode), `.playAndRecord` in `.voiceChat` mode, still
/// mixing with other audio (Sill never stops the person's music), to the speaker rather than the receiver, and
/// a Bluetooth headset's microphone in call quality. Back to `.playback` once the last recorder goes while others
/// play. Nothing else in the app sets the category.
private enum SharedSession {
    private static let lock = NSLock()
    private static var engines = 0
    /// Engines in their voice mode; read alone (`prepareCategory`) under its own lock, never behind an activation.
    private static let recordersLock = NSLock()
    private static var recorders = 0

    private static func category(recording: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if recording {
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothHFP])
        } else {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        }
    }

    /// Activated for one more engine (recording, for one in its voice mode), or Picture in Picture's hold.
    static func take(recording: Bool = false) throws {
        try lock.withLock {
            let session = AVAudioSession.sharedInstance()
            let records = recording || recordersLock.withLock { recorders > 0 }
            try category(recording: records)
            try? session.setPreferredSampleRate(AudioPlayout.rate)
            try? session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
            engines += 1
            if recording { recordersLock.withLock { recorders += 1 } }
        }
    }

    /// One more holder, counted as a recorder, of the session a voice engine has active now, so that it stays active while
    /// that engine is made again (`configurationChanged`): nothing is asked of iOS. Given back with `give(recording: true)`.
    /// False when no recorder holds the session: nothing to keep.
    static func keepRecording() -> Bool {
        lock.withLock {
            let holds = recordersLock.withLock { () -> Bool in
                guard recorders > 0 else { return false }
                recorders += 1
                return true
            }
            if holds { engines += 1 }
            return holds
        }
    }

    /// The category every holder sets (`take`), set without activating anything: Picture in Picture needs a
    /// `.playback` session (Apple: "Configuring your app for media playback"). Not under the lock: it is the
    /// category `take` sets too, so the order of the two does not matter, and the main thread, which calls this,
    /// must never wait behind another holder's activation.
    static func prepareCategory() {
        // A microphone recording keeps its category: Picture in Picture plays in it too.
        guard recordersLock.withLock({ recorders == 0 }) else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        } catch {
            print("audio: Picture in Picture: the audio session's category: \(error.localizedDescription)")
        }
    }

    /// One engine fewer (`recording`: one in its voice mode); the last lets the session go, and the last recorder
    /// puts the playing category back for the others.
    static func give(recording: Bool = false) {
        lock.withLock {
            engines = max(0, engines - 1)
            let left = recordersLock.withLock { () -> Int in
                if recording { recorders = max(0, recorders - 1) }
                return recorders
            }
            guard engines == 0 else {
                if recording, left == 0 { try? category(recording: false) }
                return
            }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

/// A voice engine's tap's buffers, counted on the tap's thread and read on the output's queue.
private final class TapCount {
    private let lock = NSLock()
    private var n = 0
    var count: Int { lock.withLock { n } }
    func add() { lock.withLock { n += 1 } }
    func reset() { lock.withLock { n = 0 } }
}

/// AVAudioPCMBuffers of the player's format, a packet and a frame long (a frame gained fits), 32 to
/// start and more when all are out (the guard has no bound, and a picture a second late holds a
/// hundred in the player). Returned by the player's completion handlers, on an AVFAudio queue.
private final class BufferPool {
    private let lock = NSLock()
    private var free: [AVAudioPCMBuffer] = []
    static let capacity: AVAudioFrameCount = 1024

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: AudioPlayout.rate, channels: 2)!
        free = (0..<32).compactMap { _ in AVAudioPCMBuffer(pcmFormat: format, frameCapacity: Self.capacity) }
    }

    func take(format: AVAudioFormat, frames: Int) -> AVAudioPCMBuffer? {
        lock.lock()
        if let b = free.popLast(), b.frameCapacity >= AVAudioFrameCount(frames) { lock.unlock(); return b }
        lock.unlock()
        return AVAudioPCMBuffer(pcmFormat: format, frameCapacity: max(Self.capacity, AVAudioFrameCount(frames)))
    }

    func give(_ b: AVAudioPCMBuffer) {
        lock.lock()
        free.append(b)
        lock.unlock()
    }
}

#if DEBUG
// MARK: - The test tone's clicks (DEBUG)

/// Where each click of a synthetic host's test tone (a 4 ms 2 kHz burst at each whole second of the
/// stamps' clock, Sources/SillHost/TestTone.swift) was heard, from what the manual rendering produced:
/// the console's "audio: click …" lines, the simulator gate's measure (docs/audio-plan.md S2).
private struct ClickFinder {
    /// The parts scheduled lately: where on the player's timeline, how long, and the stamp of their
    /// first frame (for a sample's stamp).
    private var parts: [(start: Double, frames: Int, stamp: Double)] = []
    /// The rendered left channel and the engine sample it starts at (the last 2 s).
    private var history: [Float] = []
    private var historyStart: AVAudioFramePosition = 0
    private var checked = Set<Int>()
    private static let click: [Float] = {
        let rate = AudioPlayout.rate, n = Int((0.004 * rate).rounded())
        return (0..<n).map { i in
            let x = Double(i)
            return Float(pow(10, -6.0 / 20) * (0.5 - 0.5 * cos(2 * .pi * x / Double(n))) * sin(2 * .pi * 2000 * x / rate))
        }
    }()

    mutating func scheduled(start: Double, frames: Int, stamp: Double) {
        parts.append((start, frames, stamp))
        if parts.count > 400 { parts.removeFirst(parts.count - 400) }
    }

    mutating func rendered(_ samples: [Float], from: AVAudioFramePosition, engine: SoundEngine, model: AudioPlayout?) {
        if history.isEmpty { historyStart = from }
        history += samples
        let keep = Int(2 * AudioPlayout.rate)
        if history.count > keep {
            let drop = history.count - keep
            history.removeFirst(drop)
            historyStart += AVAudioFramePosition(drop)
        }
        let end = historyStart + AVAudioFramePosition(history.count)
        let window = Int(0.020 * AudioPlayout.rate)
        for p in parts {
            // Each whole second of the stamps this part carries.
            let first = Int(p.stamp.rounded(.up)), last = p.stamp + Double(p.frames) / AudioPlayout.rate
            guard Double(first) < last, !checked.contains(first) else { continue }
            let expected = p.start + (Double(first) - p.stamp) * AudioPlayout.rate
            let lo = AVAudioFramePosition(expected) - AVAudioFramePosition(window)
            let hi = AVAudioFramePosition(expected) + AVAudioFramePosition(window) + AVAudioFramePosition(Self.click.count)
            guard lo >= historyStart, hi <= end else { continue }
            checked.insert(first)
            var best = -Double.infinity, at = 0
            for lag in -window...window {
                let base = Int(AVAudioFramePosition(expected) + AVAudioFramePosition(lag) - historyStart)
                var acc = 0.0
                for j in 0..<Self.click.count { acc += Double(Self.click[j]) * Double(history[base + j]) }
                if acc > best { best = acc; at = lag }
            }
            let energy = Self.click.reduce(0.0) { $0 + Double($1) * Double($1) }
            guard best > 0.3 * energy else {
                print("audio: click :\(String(format: "%02d", first % 60)) not found near its place (volume 0?)")
                continue
            }
            let heardSample = AVAudioFramePosition(expected) + AVAudioFramePosition(at)
            let ear = engine.outTime(ofEngineSample: heardSample) + SoundEngine.standInOutput
            var due = ""
            if let m = model, let floor = m.floor {
                let now = CACurrentMediaTime()
                let d = Double(first) + floor + m.delay(now: now, lag: m.pictureLag(now: now))
                due = ", \(AudioOutput.signed(ear - d)) from due now"
            }
            print("audio: click :\(String(format: "%02d", first % 60)) heard \(AudioOutput.signed(Double(at) / AudioPlayout.rate)) from where it was placed\(due)")
        }
        if checked.count > 200 { checked = Set(checked.sorted().suffix(100)) }
    }
}
#endif
