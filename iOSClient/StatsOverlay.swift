import Combine
import SwiftUI
import UIKit
import StreamProtocol

// Stats for Nerds (docs/stats-plan.md): the overlay over the picture, the sampler that fills it once a second, and the
// client's ask for the Mac's own figures (kind 58). StatsForNerds.swift has the rules and the words; nothing here
// measures anything the client and the display view do not count already.

// MARK: - The ask (kind 58)

extension StreamClient {
    /// This device's switch, as stored (off unless turned on). DEBUG `-SillStats compact|full` turns it on for a run.
    static var statsOn: Bool {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillStats"), !raw.isEmpty { return raw != "off" }
        if LatencyTest.shared != nil { return true }        // -SillLatency: the Mac's own figures, for its part
        #endif
        return UserDefaults.standard.object(forKey: StatsForNerds.key) as? Bool ?? StatsForNerds.defaultOn
    }

    /// Asks the Mac for its figures, or stops them, as the switch and the Mac's window list say (StatsForNerds.ask):
    /// at each list, at the switch, after a move. Main thread.
    func updateStatsAsk() {
        let step = StatsForNerds.ask(hostSends: StatsWire.hostSends(hostStats), switchOn: Self.statsOn, asked: statsAsked)
        statsAsked = step.asked
        switch step.send {
        case .subscribe:
            send(.macStats, payload: StatsWire.subscription)
            #if DEBUG
            print("stats: asked the Mac for its figures")
            #endif
        case .stop:
            send(.macStats, payload: StatsWire.stopping)
            macStats = nil
            #if DEBUG
            print("stats: told the Mac to stop its figures")
            #endif
        case .none:
            break
        }
        if !statsAsked { macStats = nil }
    }
}

// MARK: - The device's battery

/// The device's battery monitoring, on while any window's overlay runs (StatsForNerds.Holders) and as it was before once
/// the last has stopped. Main thread.
enum BatteryWatch {
    private static var holders = StatsForNerds.Holders()
    private static var before = false

    static func hold() {
        guard holders.hold() else { return }
        before = UIDevice.current.isBatteryMonitoringEnabled
        UIDevice.current.isBatteryMonitoringEnabled = true
    }

    static func release() {
        if holders.release() { UIDevice.current.isBatteryMonitoringEnabled = before }
    }
}

// MARK: - The sampler

/// The overlay's figures, built once a second from the client's closed second (`linkSecond`) while the switch is on, and
/// nothing at all while it is off: no subscription, no timer, no battery reading. Only the overlay observes it, so a
/// second's figures redraw the overlay alone, never the stream screen. Main thread.
final class StatsSampler: ObservableObject {
    @Published private(set) var figures = StatsForNerds.Figures()
    /// The microphone's level while `figures.microphone` shows it. Its meters are handed the levels past this object.
    private(set) var meter: MicrophoneMeter?

    private weak var client: StreamClient?
    private var subscription: AnyCancellable?
    private var deviceKind = "iPhone"
    /// The last minute's seconds, oldest first: frames that never reached the screen and those a newer one overtook (nil
    /// where not known: FramePace.Second), frames thrown away waiting for a keyframe, keyframes.
    private var minute: [Second] = []
    typealias Second = (dropped: Int?, overtaken: Int?, repeated: Int?, waited: Int, keyframes: Int)
    private var history: [Int] = []
    /// The microphone's packets, second by second, while the Mac hears it: the last minute's, and when it was last read.
    private var micSeconds: [(packets: Int, dropped: Int, length: Double)] = []
    private var micReadAt: TimeInterval?
    /// This sampler has the device's battery monitoring on (BatteryWatch).
    private var watchesBattery = false
    #if DEBUG
    private var mocked = false
    #endif

    /// Starts or stops with the switch. Idempotent.
    func run(_ on: Bool, client: StreamClient, deviceKind: String) {
        self.deviceKind = deviceKind
        #if DEBUG
        if mocked { return }
        #endif
        if on {
            guard subscription == nil || self.client !== client else { return }
            self.client = client
            if !watchesBattery { watchesBattery = true; BatteryWatch.hold() }
            client.displayView.countsRefreshes = true
            subscription = client.linkSecond.$stats.sink { [weak self] stats in self?.tick(stats) }
        } else {
            if subscription != nil { self.client?.displayView.countsRefreshes = false }
            subscription = nil
            minute = []
            history = []
            forgetMicrophone()
            if watchesBattery { watchesBattery = false; BatteryWatch.release() }
        }
    }

    /// The session ended with the switch on: its stream screen and this sampler go, and what it had on goes with them.
    deinit {
        if watchesBattery { DispatchQueue.main.async { BatteryWatch.release() } }
    }

    /// One second: the client's (nil between sessions, when the figures say only what the device knows).
    private func tick(_ stats: StreamClient.LinkStats?) {
        guard let client else { return }
        if let stats, client.connected {
            minute = Array((minute + [(stats.pace?.dropped, stats.pace?.overtaken, stats.pace?.even.flatMap { $0.longest == nil ? nil : $0.repeats }, stats.waited, stats.keyframes)]).suffix(60))
            history = StatsForNerds.history(history, adding: stats.fps)
        } else {
            minute = []
            history = []
        }
        var now = Self.figures(client: client, stats: stats, minute: minute, history: history,
                               deviceKind: deviceKind)
        now.microphone = readMicrophone(client)
        figures = now
    }

    /// The microphone's facts this second, and its meter: nothing at all unless it is shared, records, and the Mac's word is
    /// that an app there uses it.
    private func readMicrophone(_ client: StreamClient) -> StatsForNerds.Microphone? {
        guard StatsForNerds.hears(shared: MicrophoneSwitch.shared.on, recording: client.micRuns, macUses: client.micState?.wanted == true),
              let capture = client.micCapture, let format = capture.format?.format else { forgetMicrophone(); return nil }
        let now = ProcessInfo.processInfo.systemUptime, read = capture.meter.taken()
        if meter === capture.meter, let last = micReadAt {
            micSeconds = Array((micSeconds + [(read.packets, read.dropped, now - last)]).suffix(60))
        } else {
            // What was counted before the first look has no length.
            micSeconds = []
        }
        meter = capture.meter
        micReadAt = now
        return StatsForNerds.Microphone(codec: format.codec, rate: format.sampleRate, channels: format.channels, bitrate: format.bitrate,
                                        packets: MicrophoneLevel.rate(micSeconds.suffix(5).map { ($0.packets, $0.length) }),
                                        dropped: micSeconds.reduce(0) { $0 + $1.dropped })
    }

    private func forgetMicrophone() {
        meter = nil
        micSeconds = []
        micReadAt = nil
    }

    /// What the device knows this second, from the client and the system.
    static func figures(client: StreamClient, stats s: StreamClient.LinkStats?, minute: [Second],
                        history: [Int], deviceKind: String) -> StatsForNerds.Figures {
        var f = StatsForNerds.Figures()
        let host = client.settings.host
        // Picture
        f.arriving = s?.fps ?? 0
        // Between arriving and the screen (FramePace): shown, the wait, the screen's own rate.
        f.shown = s?.pace?.shown
        f.screenRate = s?.pace?.screen
        f.screenAsked = s?.pace?.asked
        f.screenRaised = s?.pace?.raised == true
        f.toShown = s?.pace?.toShown
        f.decode = s?.pace?.decode
        f.even = s?.pace?.even
        f.lead = s?.pace?.lead
        // The Mac's own word on what holds the rate, while it is this second's.
        let runs = host.map { h in h.away.map { $0.awayRunning ? $0.awayBitrate : $0.homeBitrate } ?? h.settings.bitrate }
        let heldBy = client.macStats.flatMap { ProcessInfo.processInfo.systemUptime - $0.at < 3 ? $0.figures.heldBy : nil }
        f.rateReason = FramePace.reason(stream: host?.stream?.fps, screen: StreamClient.screenMaximumFPS(client.displayView.window?.windowScene?.screen),
                                        limit: host.map { StreamFrameRate.shown(own: client.ownFrameRate, limit: $0.settings.maxFPS) }, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
                                        away: client.awayCapsFrameRate, softwareEncoder: host?.softwareEncoder == true, heldBy: heldBy, veryLow: runs == QualityPreset.veryLow.rawValue)
        if client.videoSize.width > 0, client.videoSize.height > 0 {
            f.pixelWidth = Int(client.videoSize.width)
            f.pixelHeight = Int(client.videoSize.height)
            f.codec = HDRWords.codec(client.hdrPicture)     // the only codec the display view decodes, and its light
            if client.hdrPicture.isOn, let room = HDRScreen.room(of: client.displayView.window?.windowScene?.screen) {
                f.room = HDRWords.room(now: room.now, most: room.most, device: deviceKind)
                #if DEBUG
                // -SillHDRLog: what the frames hold, beside what the screen gives, for one screenshot.
                if HDRTest.logs { f.room = HDRWords.room(now: room.now, most: room.most, device: deviceKind) + " · picture " + (client.displayView.light.map(HDRPicture.words) ?? "not measured yet") }
                #endif
            }
        }
        f.scale = host?.settings.captureScale
        f.macRate = host?.stream?.fps
        f.targetMbps = host?.stream?.mbps
        f.targetUnder1 = host?.stream.flatMap { $0.kbps == nil ? nil : $0.rate }
        f.mbps = Double(s?.videoBytes ?? 0) * 8 / 1_000_000
        f.frameAge = s?.frameAge.map { StatsForNerds.Spread(typical: $0.median, worst: $0.max) }
        f.droppedMinute = minute.contains { $0.dropped != nil } ? minute.compactMap(\.dropped).reduce(0, +) : nil
        f.overtakenMinute = minute.contains { $0.overtaken != nil } ? minute.compactMap(\.overtaken).reduce(0, +) : nil
        f.repeatedMinute = minute.contains { $0.repeated != nil } ? minute.compactMap(\.repeated).reduce(0, +) : nil
        f.waitedMinute = minute.reduce(0) { $0 + $1.waited }
        f.keyframesMinute = minute.reduce(0) { $0 + $1.keyframes }
        f.keyframeAsks = client.keyframeAsks
        f.history = history
        // Network
        if let remote = client.remoteRoute {
            f.route = String(localized: "Remote", comment: "How a device reaches the Mac: a remote connection")
            f.remoteHow = remote.phrase
        } else {
            f.route = client.route?.word
            f.macSide = StatsForNerds.MacSide(cameInOn: client.settings.host?.cameInOn)
        }
        f.keyExchange = client.keyExchange?.statsLine
        f.keyMark = client.keyExchange.map { !$0.quantumSafe ? .lock : client.quantumStanding == .proved ? .both : .safe }
        f.roundTrip = s?.rtt.map { StatsForNerds.Spread(typical: $0.median, worst: $0.max) }
        f.jitter = s?.jitterMs
        f.received = s?.received ?? 0
        // Mac
        f.macName = client.macName.isEmpty ? nil : client.macName
        f.macSill = client.hostVersion
        f.olderMac = client.connected && !StatsWire.hostSends(client.hostStats)
        if let mac = client.macStats {
            f.macModel = mac.figures.model
            f.macOS = mac.figures.macOS
            f.encoder = mac.figures.encoder
            // The second's counts only while they are this second's: a Mac that went quiet leaves them out.
            if ProcessInfo.processInfo.systemUptime - mac.at < 3 {
                f.encodeMs = mac.figures.encodeMs
                f.encodeMaxMs = mac.figures.encodeMaxMs
                f.macAgeMs = mac.figures.ageMs
                f.macAgeMaxMs = mac.figures.ageMaxMs
                f.captured = mac.figures.captured
                f.macDisplay = mac.figures.displayHz.flatMap { $0 > 0 ? $0 : nil }
                f.encoded = mac.figures.encoded
                f.skipped = mac.figures.skipped
                f.sent = mac.figures.sent
                f.linkDropped = mac.figures.dropped
                f.link = mac.figures.link
                f.linkMbps = mac.figures.linkMbps
                f.askedMbps = mac.figures.askedMbps
            }
        }
        f.streaming = streaming(client)
        // The Mac's battery, only from a Mac that has one: the window list's `macBattery` (MacBattery; `{}` from a Mac
        // without one, nothing from a Mac before it: no row either way).
        f.macBattery = client.macBattery?.percent
        f.macCharging = client.macBattery?.charging == true
        // This device
        f.deviceKind = deviceKind
        f.deviceModel = "\(UIDevice.current.model) (\(ClientStatsReporter.hardwareIdentifier))"
        f.system = UIDevice.current.systemVersion
        f.appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        f.appBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        f.thermal = thermal(ProcessInfo.processInfo.thermalState)
        f.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let level = UIDevice.current.batteryLevel
        f.battery = UIDevice.current.isBatteryMonitoringEnabled && level >= 0 ? Int((level * 100).rounded()) : nil
        // Sound, while the Mac's plays
        if let format = client.sound.playingFormat {
            f.soundCodec = format.codec
            f.soundRate = format.rate
            f.soundChannels = format.channels
            f.soundBehind = s?.soundBehindMs
            f.soundLate = s?.soundLate
        }
        return f
    }

    /// The thermal state in the panel's words; nil for one a later iOS adds (its part of the row left out).
    static func thermal(_ state: ProcessInfo.ThermalState) -> StatsForNerds.Thermal? {
        switch state {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return nil
        }
    }

    /// What streams, from the window list and kind 16: a window of an app, the Desktop's stop, or the Virtual Desktop.
    static func streaming(_ client: StreamClient) -> StatsForNerds.Streaming? {
        switch client.active {
        case .none: return client.connected ? .nothing : nil
        case .window(let id): return .window(app: client.windows.first { $0.id == id }?.appName ?? "")
        case .desktop:
            if let virtual = client.hostDesktopVirtual, virtual == client.hostDesktopDisplay {
                let vd = client.settings.host?.virtualDesktopState
                let parts = vd?.size.flatMap(VirtualDesktopState.parse)
                return .virtualDesktop(width: parts?.widthPt, height: parts?.heightPt, scale: parts?.scale, hz: vd?.hz)
            }
            return .desktop(stop: (client.hostDesktopDisplays ?? 0) > 1 ? client.hostDesktopDisplay : nil)
        }
    }

    #if DEBUG
    /// The harness's figures (`-SillStats compact|full`, `-SillStatsMac old|battery|ethernet|cable`): made up, still, every row shown.
    func mock(deviceKind: String, mac: String?) {
        mocked = true
        var f = StatsForNerds.Figures()
        f.arriving = 116; f.shown = 115; f.pixelWidth = 1958; f.pixelHeight = 1188; f.codec = "HEVC"; f.scale = 1
        f.macRate = 120; f.macDisplay = 120; f.targetMbps = 30; f.mbps = 18.4; f.frameAge = .init(typical: 4, worst: 11)
        f.screenRate = 120; f.screenAsked = 120; f.overtakenMinute = 14; f.repeatedMinute = 21
        f.even = .init(repeats: 3, macs: 1, unseen: 2, longest: 16.7, held: 64); f.lead = 16.7
        f.sent = 116; f.linkDropped = 1; f.link = MacStats.ethernet; f.linkMbps = 1000
        f.droppedMinute = 1; f.waitedMinute = 0; f.keyframesMinute = 3; f.keyframeAsks = 1
        f.history = (0..<60).map { 112 + ($0 * 7 % 9) - ($0 % 13 == 0 ? 30 : 0) }
        f.route = "Wi\u{2011}Fi"; f.roundTrip = .init(typical: 7, worst: 31); f.jitter = 2; f.received = 412_300_000
        let exchange = MockCatalog.keyExchange() ?? .sample(offered: true, chosen: true)
        f.keyExchange = exchange.statsLine
        f.keyMark = !exchange.quantumSafe ? .lock : UserDefaults.standard.string(forKey: "SillMockQuantumIdentity") == "proved" ? .both : .safe
        f.macName = UserDefaults.standard.string(forKey: "SillMockMacName") ?? "Mac mini"
        f.macModel = "Mac16,10"; f.macOS = "27.2.1"; f.macSill = "0.7.1"
        f.streaming = .virtualDesktop(width: 979, height: 594, scale: 2, hz: 120)
        f.encoder = MacStats.hardware; f.encodeMs = 4.1; f.encodeMaxMs = 9.3; f.captured = 118; f.encoded = 117; f.skipped = 1
        f.macAgeMs = 5.2; f.macAgeMaxMs = 11.4
        if mac == "battery" { f.macBattery = 82; f.macCharging = true }
        if mac == "ethernet" { f.macSide = .ethernet }
        if mac == "cable" {     // the longest rows: the USB cable, a rate and a target with their reasons, Picture Smoothing
            f.route = "Wired"; f.link = MacStats.cable; f.linkMbps = 480; f.targetMbps = 160; f.askedMbps = 300
            f.arriving = 58; f.shown = 58; f.macRate = 60; f.rateReason = .setting
            f.screenRaised = true
            f.toShown = .init(typical: 7.9, worst: 14.1); f.decode = .init(typical: 2.1, worst: 4)
            f.captured = 76; f.encoded = 31; f.sent = 29; f.skipped = 45; f.linkDropped = 2
        }
        if mac == "old" {
            f.olderMac = true
            f.macModel = nil; f.macOS = nil; f.encoder = nil; f.encodeMs = nil; f.encodeMaxMs = nil
            f.macAgeMs = nil; f.macAgeMaxMs = nil
            f.captured = nil; f.encoded = nil; f.skipped = nil; f.macDisplay = nil
            f.sent = nil; f.linkDropped = nil; f.link = nil; f.linkMbps = nil
        }
        f.deviceKind = deviceKind; f.deviceModel = "\(UIDevice.current.model) (iPhone18,9)"; f.system = UIDevice.current.systemVersion
        f.appVersion = "0.7.1"; f.appBuild = "4"; f.thermal = .nominal; f.lowPower = false; f.battery = 64
        f.soundCodec = "aac-eld"; f.soundRate = 48_000; f.soundChannels = 2; f.soundBehind = 86; f.soundLate = 0
        if UserDefaults.standard.bool(forKey: "SillStatsMic") {
            f.microphone = .init(codec: "aac-eld", rate: 48_000, channels: 1, bitrate: 64_000, packets: 100, dropped: 0)
            mockMicrophone()
        }
        figures = f
        // `-SillStatsTick 1`: the figures change once a second as a live session's do (the harness's CPU cases measure
        // the overlay's own cost against the switch off); still otherwise, so the photos compare pixel for pixel.
        guard UserDefaults.standard.bool(forKey: "SillStatsTick"), mockTimer == nil else { return }
        var n = 0
        mockTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            n += 1
            var g = self.figures
            g.arriving = 110 + n % 11; g.shown = g.arriving - n % 2; g.mbps = 15 + Double(n % 70) / 10
            g.frameAge = .init(typical: 3 + n % 4, worst: 9 + n % 13); g.roundTrip = .init(typical: 5 + n % 5, worst: 20 + n % 17)
            g.jitter = n % 4; g.received += 2_300_000; g.encodeMs = 3.5 + Double(n % 9) / 10
            g.history = StatsForNerds.history(g.history, adding: g.arriving)
            self.figures = g
        }
    }
    private var mockTimer: Timer?

    /// `-SillStatsMic 1`: a scripted voice, never a microphone: words of a few syllables with pauses between, as levels, a
    /// buffer's five every tenth of a second under `-SillStatsTick 1`, else two seconds of them at once, still.
    private func mockMicrophone() {
        let made = MicrophoneMeter()
        meter = made
        func voice(_ i: Int) -> Float {
            let t = Double(i) * 0.02, word = t.truncatingRemainder(dividingBy: 1.7)
            guard word < 1.2 else { return 0.06 + 0.02 * Float(sin(t * 40)) }
            return Float(0.12 + 0.62 * abs(sin(word * 7.5)) * (0.75 + 0.25 * sin(t * 23)))
        }
        var next = 0
        func buffer() -> [Float] { defer { next += MicrophoneLevel.slices }; return (next..<next + MicrophoneLevel.slices).map(voice) }
        if UserDefaults.standard.bool(forKey: "SillStatsTick") {
            micTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in made.show(buffer(), after: 0.1) }
        } else {
            // Once the meters are on screen.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { for _ in 0..<31 { made.show(buffer(), after: 0) } }
        }
    }
    private var micTimer: Timer?
    #endif
}

// MARK: - What the overlay keeps off

/// The rectangles, in the stream screen's space (TourSpace), that Stats for Nerds never covers: a notice, a chip, the
/// recording's light, Full Screen's hint. A view says it with `.statsKeepOff()`; the drafts' views say it the same way
/// (docs/stats-plan.md, "Wiring for the drafts").
struct StatsKeepOffKey: PreferenceKey {
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value.append(contentsOf: nextValue()) }
}

extension View {
    /// This view's frame is one Stats for Nerds keeps off, while `active`.
    func statsKeepOff(_ active: Bool = true) -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: StatsKeepOffKey.self, value: active ? [g.frame(in: .named(TourSpace.name))] : [])
        })
    }
}

// MARK: - The overlay

/// The strip (`116 fps · 7 ms · 18.4 Mbps · Wi‑Fi`) or the panel, at the corner StatsForNerds.place gives in the
/// picture's area. A tap on the strip opens the panel, a tap on the panel's title folds it back, and the size last used
/// is kept. Only the overlay takes those taps: everything beside it goes to the picture. Its own colours and type, as
/// the app's chips: the bar's colour, a little translucent, no blur (a blur would be drawn again at every frame of the
/// picture under it).
struct StatsOverlay: View {
    @ObservedObject var sampler: StatsSampler
    /// The picture's area, inside the safe area, in the stream screen's space.
    let area: CGRect
    let keepOff: [CGRect]

    @AppStorage(StatsForNerds.sizeKey) private var sizeRaw = StatsForNerds.Size.compact.rawValue
    @State private var stripSize: CGSize = .zero
    @State private var panelContent: CGFloat = 0
    @State private var copied = false

    static let panelWidth: CGFloat = 300
    static let panelMinWidth: CGFloat = 220

    var body: some View {
        let f = sampler.figures
        let size = Self.size(sizeRaw)
        let panelFrame = size == .full
            ? StatsForNerds.placePanel(wanted: CGSize(width: Self.panelWidth, height: panelContent > 0 ? panelContent + Self.headerHeight + Self.padding : 360),
                                       minWidth: Self.panelMinWidth, area: area, keepOff: keepOff)
            : nil
        let stripFrame = panelFrame == nil && stripSize.width > 0
            ? StatsForNerds.place(wanted: stripSize, minHeight: stripSize.height, minWidth: min(stripSize.width, 140), area: area, keepOff: keepOff)
            : nil
        ZStack(alignment: .topLeading) {
            // The strip and the panel's rows measured, never drawn and never touched.
            Color.clear.frame(width: 0, height: 0)
                .overlay(alignment: .topLeading) {
                    strip(f, live: false).fixedSize().hidden()
                        .background(GeometryReader { g in Color.clear.preference(key: StatsStripSizeKey.self, value: g.size) })
                }
                .overlay(alignment: .topLeading) {
                    if size == .full {
                        rows(f, live: false).frame(width: Self.panelWidth - 2 * Self.padding).fixedSize(horizontal: false, vertical: true).hidden()
                            .background(GeometryReader { g in Color.clear.preference(key: StatsPanelHeightKey.self, value: g.size.height) })
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if let r = panelFrame {
                panel(f, height: r.height)
                    .frame(width: r.width, height: r.height, alignment: .topLeading)
                    .position(x: r.midX, y: r.midY)
            } else if let r = stripFrame {
                strip(f, live: true)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: r.width, height: r.height)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.bar.opacity(0.82)))
                    .contentShape(Rectangle())
                    .onTapGesture { sizeRaw = StatsForNerds.Size.full.rawValue }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(StatsForNerds.Copy.title + ": " + StatsForNerds.compactSpoken(f))
                    .accessibilityHint("Shows all the figures.")
                    .accessibilityAddTraits(.isButton)
                    .position(x: r.midX, y: r.midY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onPreferenceChange(StatsStripSizeKey.self) { stripSize = CGSize(width: ceil($0.width), height: ceil($0.height)) }
        .onPreferenceChange(StatsPanelHeightKey.self) { panelContent = ceil($0) }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    static func size(_ raw: String) -> StatsForNerds.Size {
        #if DEBUG
        if let harness = UserDefaults.standard.string(forKey: "SillStats"), harness == "full" || harness == "compact" {
            return StatsForNerds.size(harness)
        }
        #endif
        return StatsForNerds.size(raw)
    }

    static let padding: CGFloat = 10
    static let headerHeight: CGFloat = 40

    /// The strip's line, and the microphone's level at its end while the Mac hears it. `live`: the copy on screen, not the
    /// one that is only measured, whose meter is a blank of the same size.
    private func strip(_ f: StatsForNerds.Figures, live: Bool) -> some View {
        HStack(spacing: 5) {
            Text(StatsForNerds.compact(f))
                .font(.caption.monospacedDigit())
            if f.microphone != nil {
                Image(systemName: "mic.fill").font(.system(size: 9)).foregroundStyle(Palette.accent)
                level(live).frame(width: 26, height: 12)
            }
        }
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
    }

    @ViewBuilder private func level(_ live: Bool) -> some View {
        if live { MicrophoneMeterView(meter: sampler.meter) } else { Color.clear }
    }

    private func panel(_ f: StatsForNerds.Figures, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                // The title folds the panel back to the strip.
                HStack(spacing: 4) {
                    Image(systemName: "chevron.up").font(.caption2.weight(.semibold)).accessibilityHidden(true)
                    Text(StatsForNerds.Copy.title).font(.footnote.weight(.semibold))
                }
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { sizeRaw = StatsForNerds.Size.compact.rawValue }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(StatsForNerds.Copy.title)
                .accessibilityHint("Shows fewer figures.")
                .accessibilityAddTraits([.isHeader, .isButton])
                Button(action: { copy(f) }) {
                    Label(copied ? StatsForNerds.Copy.copied : StatsForNerds.Copy.copy, systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(copied ? Palette.accent : Palette.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(Palette.control))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copied ? StatsForNerds.Copy.copied : String(localized: "Copy the figures"))
            }
            .frame(height: Self.headerHeight)
            .padding(.horizontal, Self.padding)
            ScrollView(.vertical) {
                rows(f, live: true)
                    .padding(.horizontal, Self.padding)
                    .padding(.bottom, Self.padding)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxHeight: height, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.bar.opacity(0.86)))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func rows(_ f: StatsForNerds.Figures, live: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(StatsForNerds.sections(f).enumerated()), id: \.offset) { index, section in
                Text(section.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.top, index == 0 ? 0 : 6)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(section.rows.enumerated()), id: \.offset) { i, row in
                    // "quantum-safe" is never cut at its hyphen where the row takes two lines.
                    let words = Text(row.mark == nil ? row.text : row.text.replacingOccurrences(of: "-", with: "\u{2011}"))
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if let mark = row.mark {
                            LatticeMark(mark: Self.drawn(mark)).frame(width: 13, height: 13)
                                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                        }
                        words.fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Palette.text)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(row.spoken)
                    if section.graphAfter == i + 1 {
                        StatsGraph(history: f.history, ceiling: f.macRate)
                            .frame(height: 28)
                            .padding(.vertical, 3)
                    }
                    if section.levelAfter == i + 1 {
                        level(live)
                            .frame(height: 22)
                            .padding(.vertical, 3)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func drawn(_ mark: StatsForNerds.KeyMark) -> ConnectionDetails.Mark {
        switch mark {
        case .lock: return .lock
        case .safe: return .safe
        case .both: return .both
        }
    }

    private func copy(_ f: StatsForNerds.Figures) {
        StreamClient.copyFromSill(StatsForNerds.copied(f, at: Date()))
        UIAccessibility.post(notification: .announcement, argument: StatsForNerds.Copy.copied)
        withAnimation(.easeOut(duration: 0.15)) { copied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation(.easeOut(duration: 0.2)) { copied = false } }
    }
}

private struct StatsStripSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { let n = nextValue(); if n != .zero { value = n } }
}

private struct StatsPanelHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The last minute's frames a second, one line, drawn once a second with the figures.
struct StatsGraph: View {
    let history: [Int]
    let ceiling: Int?

    var body: some View {
        Canvas { context, size in
            guard history.count >= 2 else { return }
            let top = Double(max(ceiling ?? 0, history.max() ?? 1, 1))
            let step = size.width / CGFloat(59)
            let start = size.width - step * CGFloat(history.count - 1)
            var path = Path()
            for (i, v) in history.enumerated() {
                let point = CGPoint(x: start + step * CGFloat(i), y: size.height * (1 - CGFloat(Double(v) / top)))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: .color(Palette.accent), lineWidth: 1.5)
        }
        .accessibilityElement()
        .accessibilityLabel(StatsForNerds.Copy.graphLabel)
        .accessibilityValue(history.isEmpty ? "" : "low \(history.min() ?? 0), high \(history.max() ?? 0)")
    }
}
