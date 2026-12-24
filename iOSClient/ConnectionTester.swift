import Network
import QuartzCore
import StreamProtocol
import SwiftUI
import UIKit

/// Connection Test on this device (docs/connection-test-plan.md): runs one when a person taps Start Test, about 20 seconds, and
/// keeps the last result (`ConnectionTest.Report`, on this device alone). Nothing of it runs or listens otherwise:
/// StreamClient's `testProbe` is nil, and no timer, monitor or socket is there.
///
/// The steps, one after another: both machines' links and their ways to the router, with 50 round trips over the same 5 s; the
/// speed to this device, then to the Mac, 2 s each on the stream's own connection; the Mac's moving picture for 8 s. With a Mac
/// from before the test (`WindowList.connectionTest` nil) this device's side, the round trips and the frames that come.
///
/// Main actor; what comes from the network queue goes through ConnectionProbe.
@MainActor final class ConnectionTester: ObservableObject {
    typealias Test = ConnectionTest
    typealias Running = ConnectionTest.Words.Running

    /// A test as it runs, for the page.
    struct Live: Equatable {
        var step = Running.links
        /// What each finished step came to, in a few words.
        var said: [Running: String] = [:]
        var steps = Running.allCases
        var began = ProcessInfo.processInfo.systemUptime
        var seconds = Test.Limits.total
        /// The running speed, in Mb/s, ten a second.
        var curve: [Double] = []
    }

    @Published private(set) var live: Live?
    @Published private(set) var report: Test.Report?
    private weak var client: StreamClient?
    private var work: Task<Void, Never>?
    private var probe: ConnectionProbe?
    /// The seconds the display view closed while the picture ran.
    private var paces: [(at: Double, stats: StreamClient.LinkStats)] = []

    init(_ client: StreamClient) {
        self.client = client
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillConnectionTest") { mock(raw); return }
        #endif
        report = UserDefaults.standard.data(forKey: Self.key).flatMap { Wire.decode(Test.Report.self, from: $0) }
    }
    static let key = "Sill.connectionTest"

    var running: Bool { live != nil }
    /// The Mac takes part (`WindowList.connectionTest`).
    var macTakesPart: Bool { ConnectionTestWire.takes(client?.hostConnectionTest) }
    /// This device is away from home, as the session is.
    var away: Bool { client?.remoteRoute != nil }
    /// The session runs over cellular data: the test asks first.
    var cellular: Bool { client?.connection?.currentPath?.usesInterfaceType(.cellular) == true }

    func start() {
        guard work == nil, let client, client.connected, let c = client.connection else { return }
        client.noteAction()
        var l = Live()
        if !macTakesPart { l.steps = [.links, .trips]; l.seconds = 6 }
        live = l
        DeviceIdleTimer.shared.used()
        work = Task { [weak self] in
            let done = await self?.run(client, c)
            guard let self else { return }
            self.finish(done ?? nil, client)
        }
    }

    /// Stop, Settings closed, or the session gone: over at once, the last result as it was.
    func stop() {
        guard let work else { return }
        work.cancel()
    }

    /// StreamClient's second, on main (`secondClosed`).
    func second(_ stats: StreamClient.LinkStats) {
        if live?.step == .picture || !macTakesPart { paces.append((CACurrentMediaTime(), stats)) }
    }

    private func finish(_ done: Test.Report?, _ client: StreamClient) {
        if let test = probe?.test, macTakesPart {
            if let done { client.send(.connectionTest, payload: ConnectionTestWire.payload(.init(test: test, step: .result, report: done))) }
            client.send(.connectionTest, payload: ConnectionTestWire.payload(.init(test: test, step: .end)))
        }
        client.setTestProbe(nil)
        probe = nil
        paces = []
        work = nil
        live = nil
        guard let done else { return }
        report = done
        UserDefaults.standard.set(Wire.encode(done), forKey: Self.key)
        UIAccessibility.post(notification: .announcement, argument: Test.Words.headline(done))
        #if DEBUG
        print("connection test:\n" + Test.Words.copyText(done, when: ""))
        #endif
    }

    // MARK: The run

    /// Nil: stopped.
    private func run(_ client: StreamClient, _ c: NWConnection) async -> Test.Report? {
        let test = Int.random(in: 1...1_000_000), takes = macTakesPart
        var report = Test.Report(at: Date().timeIntervalSince1970)
        report.between.away = away
        let probe = ConnectionProbe(test: test)
        self.probe = probe
        client.setTestProbe(probe)
        paces = []
        func ask(_ step: ConnectionTestWire.Step) {
            client.send(.connectionTest, payload: ConnectionTestWire.payload(.init(test: test, step: step, away: away)))
        }
        /// The Mac's answer to a step, or its end of the test; nil after `seconds` without either, or once the session is gone.
        func answer(_ to: ConnectionTestWire.Step, within seconds: Double, each: () -> Void = {}) async -> ConnectionTestWire.Answer? {
            let until = CACurrentMediaTime() + seconds
            while CACurrentMediaTime() < until, !Task.isCancelled, client.connection === c {
                if let a = probe.answer(to: to) { return a }
                try? await Task.sleep(for: .milliseconds(50))
                each()
            }
            return nil
        }
        func said(_ step: Running, _ words: String?) { if let words { live?.said[step] = words } }
        func next(_ step: Running) { live?.step = step; live?.curve = [] }

        // The two links, and the round trips meanwhile.
        if takes { ask(.start) }
        let route = client.route, remote = client.remoteRoute
        let transfer = c.startDataTransferReport()
        async let mine = DeviceSide.read(c, route: route, remote: remote)
        var mac: ConnectionTestWire.Answer?
        for i in 0..<Test.Limits.trips {
            guard !Task.isCancelled, client.connection === c else { return nil }
            client.sendTestPing(on: c, probe)
            try? await Task.sleep(for: .seconds(Test.Limits.tripGap))
            if takes, mac == nil { mac = probe.answer(to: .start) }
            // The links are read in about a second and a half, the Mac's when its answer is here.
            if live?.step == .links, takes ? mac != nil : i == 15 { next(.trips) }
        }
        try? await Task.sleep(for: .milliseconds(300))
        report.device = await mine
        report.between.trips = probe.takeTrips()
        if takes, mac == nil { mac = await answer(.start, within: 5) }
        guard !Task.isCancelled else { return nil }
        DeviceSide.radio(await transfer.collected(), into: &report.device)
        report.mac = mac?.mac
        report.between.away = away || mac?.away == true
        if report.device.link == Test.Link.cable.rawValue { report.device.speed = report.mac?.speed }
        if let p = mac?.picture { report.picture = p }
        said(.links, [Test.Words.shortLink(report.device), report.mac.flatMap(Test.Words.shortLink)].compactMap { $0 }.joined(separator: ", "))
        said(.trips, report.between.trips.map { Test.Words.time($0.middle) })

        guard takes else {
            report.speedSkip = Test.Skip.older.rawValue
            arrived(into: &report, client)
            return report
        }
        guard mac != nil else {
            report.speedSkip = Test.Skip.stopped.rawValue; report.pictureSkip = report.speedSkip
            return report
        }
        report.speedSkip = mac?.speedSkip
        report.pictureSkip = mac?.pictureSkip

        // The speeds.
        if report.speedSkip == nil {
            next(.down)
            ask(.down)
            let a = await answer(.down, within: 12) { if let now = probe.speed() { self.live?.curve.append(now) } }
            guard !Task.isCancelled else { return nil }
            report.between.down = probe.takeBurst()
            report.between.resent = a?.resent
            if a == nil || a?.speedSkip != nil { report.speedSkip = a?.speedSkip ?? Test.Skip.stopped.rawValue }
            said(.down, report.between.down.map { Test.Words.rate($0) } ?? Test.Words.skipped)
        }
        if report.speedSkip == nil {
            next(.up)
            ask(.up)
            if let go = await answer(.up, within: 3), go.speedSkip == nil {
                await UploadBurst(c, queue: client.queue, most: Test.Limits.burstBytes(away: report.away, up: true)).run { self.live?.curve.append($0) }
                ask(.upEnd)
                report.between.up = await answer(.upEnd, within: 12)?.mbps
            }
            guard !Task.isCancelled else { return nil }
            said(.up, report.between.up.map { Test.Words.rate($0) } ?? Test.Words.skipped)
        }

        // The picture.
        if report.pictureSkip == nil, !probe.ended {
            next(.picture)
            await picture(&report, client, c, probe, ask: ask) { await answer(.picture, within: $0) }
            guard !Task.isCancelled else { return nil }
        } else if report.pictureSkip == nil {
            report.pictureSkip = Test.Skip.stopped.rawValue
        }
        return report
    }

    /// The Mac's moving picture, from its first answer to its last.
    private func picture(_ report: inout Test.Report, _ client: StreamClient, _ c: NWConnection, _ probe: ConnectionProbe,
                         ask: (ConnectionTestWire.Step) -> Void, answer: (Double) async -> ConnectionTestWire.Answer?) async {
        ask(.picture)
        guard let go = await answer(4), let seconds = go.seconds, go.pictureSkip == nil else {
            report.pictureSkip = Test.Skip.read(probe.last?.pictureSkip)?.rawValue ?? Test.Skip.stopped.rawValue
            return
        }
        let began = CACurrentMediaTime()
        paces = []
        // When the screen shows each picture: iOS's word, while iOS's own layer draws. The first seconds are told apart, where
        // the picture is long enough to have others (ConnectionTest.pace).
        let settle = seconds >= Test.Limits.settle + Double(Test.Limits.steadySeconds) ? Test.Limits.settle : 0
        let luma = PictureLuma(), reader = ScreenTimes(probe, from: began + settle)
        let looker = client.smoothingRoute.systemDraws ? PictureLooker(client.displayView) { image, shown in
            reader.saw(image, luma, shown: shown)
        } : nil
        looker?.start()
        defer { looker?.stop() }
        _ = probe.takeTrips()
        while CACurrentMediaTime() - began < seconds, !Task.isCancelled, client.connection === c, !probe.ended {
            client.sendTestPing(on: c, probe)
            try? await Task.sleep(for: .milliseconds(200))
        }
        let ended = CACurrentMediaTime()
        let end = await answer(4)
        report.between.busy = probe.takeTrips()
        guard let stream = end?.picture, end?.pictureSkip == nil else {
            report.pictureSkip = Test.Skip.read(end?.pictureSkip)?.rawValue ?? Test.Skip.stopped.rawValue
            return
        }
        report.picture = stream
        // Whole seconds of the picture alone, the steady ones judged and the first told apart.
        let whole = paces.filter { $0.at >= began + 1 && $0.at <= ended + 0.1 }
        let arrived = whole.map { Test.Second(at: $0.at - began, frames: Double($0.stats.fps)) }
        let shown = whole.compactMap { p in p.stats.pace?.shown.map { Test.Second(at: p.at - began, frames: Double($0)) } }
        report.pictureSkip = Test.frames(arrived: arrived, shown: !whole.isEmpty && shown.count == whole.count ? shown : nil,
                                         length: ended - began, into: &report.picture)?.rawValue
        lead(whole.filter { $0.at - began - 1 >= settle }.map(\.stats), into: &report.picture)
        report.picture.toScreen = reader.middle.map { Test.Words.tenth($0 * 1000) }
        report.picture.give = report.picture.toScreen == nil ? nil : reader.give.map { Test.Words.tenth($0 * 1000) }
    }

    /// Of an older Mac: the stream as it came over the last seconds.
    private func arrived(into report: inout Test.Report, _ client: StreamClient) {
        let state = client.settings.host
        report.picture.fps = state?.stream?.fps
        report.picture.mbps = state?.stream?.mbps
        report.picture.width = state?.stream?.width; report.picture.height = state?.stream?.height
        frames(paces.map(\.stats), into: &report.picture)
        // A still window sends no frames: nothing to say of it.
        guard let fps = state?.stream?.fps, let shown = report.picture.shown, shown >= Double(fps) / 2 else {
            report.picture.shown = nil; report.picture.arrivedOnly = nil
            report.pictureSkip = Test.Skip.still.rawValue
            return
        }
        report.picture.sent = Double(fps)
    }

    private func frames(_ seconds: [StreamClient.LinkStats], into p: inout Test.Picture) {
        guard !seconds.isEmpty else { return }
        let shown = seconds.compactMap { $0.pace?.shown }
        let counts = shown.count == seconds.count ? shown : seconds.map(\.fps)
        p.arrivedOnly = shown.count == seconds.count ? nil : true
        p.shown = Test.Words.tenth(Double(counts.reduce(0, +)) / Double(counts.count))
        lead(seconds, into: &p)
    }

    private func lead(_ seconds: [StreamClient.LinkStats], into p: inout Test.Picture) {
        let leads = seconds.compactMap { $0.pace?.lead }
        p.lead = leads.isEmpty ? nil : Test.Words.tenth(leads.reduce(0, +) / Double(leads.count))
    }

    /// The code in each picture the screen shows, as how long after the Mac drew it. Main actor (PictureLooker's).
    private final class ScreenTimes {
        private let probe: ConnectionProbe
        private var place: LatencyCode.Place?
        private var last: Int?
        private var soughtAt = 0.0
        private var times: [Double] = []
        private(set) var give: Double?
        /// Pictures shown before this (CACurrentMediaTime's clock) are not counted.
        private let from: Double
        init(_ probe: ConnectionProbe, from: Double) { self.probe = probe; self.from = from }

        func saw(_ image: CVPixelBuffer, _ luma: PictureLuma, shown: Double) {
            let seek = place == nil && shown - soughtAt > 0.25
            if seek { soughtAt = shown }
            let code: LatencyCode.Reading? = luma.plane(of: image) { plane in
                if let place = self.place { return LatencyCode.read(plane, at: place) }
                guard seek, let found = LatencyCode.find(plane) else { return nil }
                self.place = found.place
                return found.reading
            }
            guard shown >= from, let code, code.time != last, let clock = probe.clock(at: shown) else { return }
            last = code.time
            let there = clock.there(shown), took = there - LatencyCode.whole(code.time, near: there)
            give = clock.error
            if took > -clock.error, took < 2 { times.append(max(0, took)) }
        }

        var middle: Double? {
            guard times.count >= 10 else { return nil }
            return times.sorted()[times.count / 2]
        }
    }
}

// MARK: - From the network queue

/// What a running test hears on StreamClient's network queue, under a lock; made as a test starts and gone at its end.
final class ConnectionProbe: @unchecked Sendable {
    let test: Int
    private let lock = NSLock()
    private var answers: [ConnectionTestWire.Answer] = []
    private var over = false
    private var said: ConnectionTestWire.Answer?
    private var burst = ConnectionTest.Burst()
    /// This test's own pings by their payload, in the order they went, with what each took in milliseconds.
    private var pings: [(sent: UInt64, ms: Double?)] = []
    private var clocks = LatencyMath.Clock()

    init(test: Int) { self.test = test }
    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }

    /// Kind 62 came.
    func came(_ data: Data) {
        let at = CACurrentMediaTime()
        switch ConnectionTestWire.Message.parse(data) {
        case .padding(let bytes)?: locked { burst.came(bytes + StreamMessage.headerLength, at: at) }
        case .answer(let a)? where a.test == test:
            locked { if a.to == ConnectionTestWire.Step.end.rawValue { over = true }; answers.append(a); said = a }
        default: break
        }
    }

    /// Any message the Mac stamped as it left: how far its clock is from this one (LatencyTest's rule).
    func heard(_ header: StreamHeader, bytes: Int) {
        guard bytes < 16_384, header.kind == .frame || header.kind == .tick || header.kind == .macPointer else { return }
        let at = CACurrentMediaTime()
        locked { clocks.heard(stamp: header.timestamp, at: at) }
    }

    func pinged(_ sent: UInt64) { locked { pings.append((sent, nil)) } }

    func ponged(_ sent: UInt64, ms: Double) {
        let at = CACurrentMediaTime()
        locked {
            clocks.wentRound(ms / 1000, at: at)
            if let i = pings.firstIndex(where: { $0.sent == sent }) { pings[i].ms = ms }
        }
    }

    /// The oldest answer to `step`, taken; the Mac's end of the test answers every step.
    func answer(to step: ConnectionTestWire.Step) -> ConnectionTestWire.Answer? {
        locked {
            if let i = answers.firstIndex(where: { $0.to == step.rawValue }) { return answers.remove(at: i) }
            return answers.first { $0.to == ConnectionTestWire.Step.end.rawValue }
        }
    }
    var ended: Bool { locked { over } }
    var last: ConnectionTestWire.Answer? { locked { said } }

    func takeTrips() -> ConnectionTest.Trips? {
        locked { defer { pings = [] }; return ConnectionTest.Trips(pings.compactMap(\.ms), sent: pings.count) }
    }
    func speed() -> Double? { let at = CACurrentMediaTime(); return locked { burst.now(at: at) } }
    func takeBurst() -> Double? { locked { defer { burst = ConnectionTest.Burst() }; return burst.mbps } }
    func clock(at: Double) -> LatencyMath.Clock.Estimate? { locked { clocks.estimate(at: at) } }
}

/// This device's padding to the Mac for 2 s, little enough of it waiting that Stop is quick (ConnectionTest.Limits.waiting).
private final class UploadBurst: @unchecked Sendable {
    private let connection: NWConnection, queue: DispatchQueue, most: Int
    private let piece = ConnectionTestWire.padding(now: Date().timeIntervalSince1970)
    // On `queue`.
    private var began = 0.0, handed = 0, waiting = 0, taken = 0, over = false
    private var burst = ConnectionTest.Burst()

    init(_ c: NWConnection, queue: DispatchQueue, most: Int) { connection = c; self.queue = queue; self.most = most }

    @MainActor func run(_ each: (Double) -> Void) async {
        queue.async { self.began = CACurrentMediaTime(); self.pump() }
        let until = CACurrentMediaTime() + ConnectionTest.Limits.burst
        while CACurrentMediaTime() < until, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
            if let now = queue.sync(execute: { burst.now(at: CACurrentMediaTime()) }) { each(now) }
        }
        queue.sync { over = true }
    }

    private func pump() {
        while !over, connection.state == .ready {
            let ran = CACurrentMediaTime() - began
            guard ran < ConnectionTest.Limits.burst, handed + piece.count <= most,
                  waiting < ConnectionTest.Limits.waiting(bytesPerSecond: Double(taken) / max(ran, 0.05)) else { return }
            handed += piece.count; waiting += piece.count
            connection.send(content: piece, completion: .contentProcessed { [self] error in
                waiting -= piece.count; taken += piece.count
                burst.came(piece.count, at: CACurrentMediaTime())
                if error == nil { pump() }
            })
        }
    }
}

private extension NWConnection.PendingDataTransferReport {
    /// Its report, or nil after a second without one.
    func collected() async -> NWConnection.DataTransferReport? {
        final class Once: @unchecked Sendable { var waiting: CheckedContinuation<NWConnection.DataTransferReport?, Never>? }
        let queue = DispatchQueue(label: "sill.transfer.report"), once = Once()
        return await withCheckedContinuation { done in
            once.waiting = done
            collect(queue: queue) { once.waiting?.resume(returning: $0); once.waiting = nil }
            queue.asyncAfter(deadline: .now() + 1) { once.waiting?.resume(returning: nil); once.waiting = nil }
        }
    }
}

// MARK: - This device's side

/// This device's link, its way to the router and itself, read once while a test runs. Signal strength, band and channel are not
/// to be had: iOS gives them to no ordinary app, and the network's name only with location access, which Sill does not ask for.
private enum DeviceSide {
    static func read(_ c: NWConnection, route: DiscoveryPolicy.Method?, remote: RemoteRoute?) async -> ConnectionTest.Side {
        typealias Link = ConnectionTest.Link
        var s = ConnectionTest.Side()
        let info = ProcessInfo.processInfo
        s.lowPower = info.isLowPowerModeEnabled
        switch info.thermalState {
        case .fair: s.heat = "fair"
        case .serious: s.heat = "serious"
        case .critical: s.heat = "critical"
        default: s.heat = "normal"
        }
        s.model = ConnectionTest.Side.cleanModel(ClientStatsReporter.hardwareIdentifier.components(separatedBy: " ")[0])
        let v = info.operatingSystemVersion
        s.system = "\(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
        let bundle = Bundle.main
        if let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
            s.app = version + ((bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String).map { " (\($0))" } ?? "")
        }
        let own = await PathOnce.read(), path = c.currentPath
        s.online = own.map { $0.status == .satisfied }
        s.lowData = own?.isConstrained
        if case .vpn? = remote { s.vpn = true }
        // The session's own link; through a VPN the one under it, which the system sends by.
        let under = s.vpn == true ? own : path
        switch route {
        case .wired? where remote == nil: s.link = Link.cable.rawValue
        case .direct? where remote == nil: s.link = Link.direct.rawValue
        default:
            if under?.usesInterfaceType(.wifi) == true { s.link = Link.wifi.rawValue }
            else if under?.usesInterfaceType(.cellular) == true { s.link = Link.cellular.rawValue }
            else if under?.usesInterfaceType(.wiredEthernet) == true { s.link = Link.ethernet.rawValue }
            else if own?.usesInterfaceType(.wifi) == true { s.link = Link.wifi.rawValue }
        }
        if #available(iOS 26.0, *), s.link == Link.wifi.rawValue || s.link == Link.cellular.rawValue {
            switch under?.linkQuality {
            case .good?: s.quality = "good"
            case .moderate?: s.quality = "moderate"
            case .minimal?: s.quality = "minimal"
            default: break
            }
        }
        if s.link == Link.wifi.rawValue || s.link == Link.ethernet.rawValue {
            let over = await PathOnce.read(s.link == Link.wifi.rawValue ? .wifi : .wiredEthernet)
            if let router = PathOnce.router(over), let (ms, sent) = await RouterPing.run(router, interface: over?.availableInterfaces.first?.index) {
                s.router = ConnectionTest.Trips(ms, sent: sent)
                s.routerSilent = s.router == nil ? true : nil
            }
        }
        return s
    }

    /// Wi-Fi's generation or the cellular kind, as the connection's own transfer report says it. Apple's list ends at Wi-Fi 6.
    static func radio(_ r: NWConnection.DataTransferReport?, into s: inout ConnectionTest.Side) {
        guard let radio = r?.aggregatePathReport.radioType ?? r?.pathReports.lazy.compactMap(\.radioType).first else { return }
        switch radio {
        case .wifi(let g) where s.link == ConnectionTest.Link.wifi.rawValue:
            switch g {
            case .n: s.wifi = 4
            case .ac: s.wifi = 5
            case .ax: s.wifi = 6
            default: break
            }
        case .cell(let kind) where s.link == ConnectionTest.Link.cellular.rawValue:
            switch kind {
            case .lte: s.cellular = "LTE"
            case .dualConnectivity5G, .standalone5G: s.cellular = "5G"
            case .wcdma, .cdma, .evdo: s.cellular = "3G"
            default: break
            }
        default: break
        }
    }
}

#if DEBUG
extension ConnectionTester {
    /// `-SillConnectionTest start|running|good|weak|cable|away|streaming|older`: the page in that state for a harness photo,
    /// nothing measured or sent.
    private func mock(_ name: String) {
        var r = Test.Report(at: Date().timeIntervalSince1970 - 60)
        func trips(_ a: Double, _ b: Double, _ c: Double, _ n: Int = 20) -> Test.Trips { .init(middle: a, most: b, worst: c, jitter: 0.8, sent: n, lost: 0) }
        r.device.link = "wifi"; r.device.wifi = 6; r.device.quality = "good"; r.device.router = trips(3.1, 5, 8)
        r.device.lowPower = false; r.device.heat = "normal"; r.device.online = true; r.device.lowData = false
        r.device.model = "iPhone19,4"; r.device.system = "27.1"; r.device.app = "0.8.0 (1)"
        var m = Test.Side()
        r.picture.encoded = 120; r.picture.arrived = 120
        m.link = "ethernet"; m.speed = 1000; m.router = trips(0.8, 1, 1.4); m.directWireless = false; m.wifiOn = true; m.firewall = "allows"
        m.lowPower = false; m.heat = "normal"; m.online = true; m.model = "Mac16,10"; m.system = "27.3"; m.app = "0.8.0 (41)"
        r.between.trips = trips(4.2, 6, 9.1, 50); r.between.busy = trips(5, 9, 11.7, 40); r.between.away = false
        r.between.down = 412; r.between.up = 365; r.between.resent = 0.1
        r.picture.width = 2804; r.picture.height = 1700; r.picture.fps = 120; r.picture.mbps = 80; r.picture.bitrate = 40_000_000
        r.picture.sent = 120; r.picture.shown = 119.9; r.picture.encodeMs = 3.1; r.picture.encodeMaxMs = 5.6
        r.picture.toScreen = 19; r.picture.give = 2; r.picture.lead = 8
        switch name {
        case "start": return
        case "running":
            var l = Live()
            l.step = .down; l.began -= 9; l.said = [.links: "Wi\u{2011}Fi 6, Ethernet", .trips: "4 ms"]
            l.curve = [20, 90, 210, 330, 390, 402, 398, 410, 404, 412, 406, 408]
            live = l
            return
        case "weak":
            m.link = "wifi"; m.speed = nil; m.band = "5"; m.wifi = 6; m.channel = 36; m.width = 80; m.rate = 72; m.signal = -78; m.noise = -92
            m.router = trips(22, 90, 140); m.directWireless = true; m.wifiOn = nil
            r.between.trips = trips(26, 90, 148, 50); r.between.busy = trips(27, 88, 148, 40); r.between.down = 61; r.between.up = 48; r.picture.shown = 91; r.picture.arrived = 91; r.picture.toScreen = 58
        case "cable":
            r.device.link = "cable"; r.device.speed = 480; r.device.wifi = nil; r.device.quality = nil; r.device.router = nil
            m.link = "cable"; m.speed = 480; m.router = nil; r.between.trips = trips(1, 1.2, 2, 50); r.between.down = 336; r.between.up = 318
        case "away":
            r.between.away = true; r.device.link = "cellular"; r.device.cellular = "5G"; r.device.wifi = nil; r.device.router = nil; r.device.vpn = true
            r.between.trips = trips(38, 60, 80, 50); r.between.busy = trips(37, 60, 80, 38); r.between.down = 23; r.between.up = 9
            r.picture.bitrate = 4_000_000; r.picture.fps = 60; r.picture.mbps = 4; r.picture.sent = 60; r.picture.encoded = 60; r.picture.arrived = 60; r.picture.shown = 60; r.picture.toScreen = 71
        case "streaming":
            r.speedSkip = "streaming"; r.pictureSkip = "streaming"; r.between.down = nil; r.between.up = nil; r.between.resent = nil
            r.between.busy = nil; r.picture = Test.Picture()
        case "older":
            r.speedSkip = "older"; r.between.down = nil; r.between.up = nil; r.between.resent = nil; r.between.busy = nil
            r.picture = Test.Picture(); r.picture.sent = 120; r.picture.shown = 118; r.picture.arrivedOnly = true
            report = r
            return
        default: break
        }
        r.mac = m
        report = r
    }
}
#endif
