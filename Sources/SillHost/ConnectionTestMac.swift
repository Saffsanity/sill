import CoreMedia
import CoreVideo
import CoreWLAN
import Foundation
import Network
import StreamProtocol

/// The Mac's own side of a Connection Test (docs/connection-test-plan.md): its link, its way to the router and what may slow it,
/// read once while a test runs and at no other time. Nothing leaves the network: 20 pings to the router, the rest is what macOS
/// says. No network's name is read (that would need location access), nor any address kept.
enum ConnectionTestMac {
    /// What the host knows already.
    struct Known {
        /// The session's own link: the interface it came in on, kind 58's word for it, its speed in Mb/s.
        var interface: String?
        var link: String?
        var speed: Int?
        var away = false
        var directWireless: Bool?
        /// The radio leaves the session's channel for peer-to-peer Wi-Fi now, and its round trips jump (StreamServer.radioLeaves).
        var radioLeaves = false
        var firewall: FirewallRule.Verdict?
        var app: String?
        /// A test host asks the router and the Wi-Fi nothing.
        var asks = true
    }

    static func read(_ k: Known) async -> ConnectionTest.Side {
        var s = ConnectionTest.Side()
        let info = ProcessInfo.processInfo
        s.lowPower = info.isLowPowerModeEnabled
        s.heat = heat(info.thermalState)
        s.model = StreamCoordinator.macModel
        s.system = StreamCoordinator.macOSVersion
        s.app = k.app
        s.directWireless = k.directWireless
        s.radioLeaves = k.radioLeaves ? true : nil
        switch k.firewall {
        case .off?: s.firewall = "off"
        case .allows?: s.firewall = "allows"
        case .blocks?, .blocksAll?: s.firewall = "blocks"
        case .unknown?, nil: break
        }
        let path = await PathOnce.read()
        s.online = path.map { $0.status == .satisfied }
        s.lowData = path?.isConstrained
        s.link = k.link.flatMap { ConnectionTest.Link(rawValue: $0) }?.rawValue
        s.speed = k.speed
        guard k.asks else { return s }
        // The interface the session came in on, or for one away from home, and for the Mac alone, the one its traffic leaves by.
        let own = path?.availableInterfaces.first { $0.type == .wifi || $0.type == .wiredEthernet }
        var interface = k.interface
        if k.link == nil || k.away {
            interface = own?.name
            s.link = own.map { $0.type == .wifi ? "wifi" : "ethernet" }
            if own?.type == .wiredEthernet { s.speed = own.flatMap { InterfaceSnapshot.readCable($0.name).linkSpeed }.map { $0 / 1_000_000 } }
        }
        let wifi = CWWiFiClient.shared().interface()
        s.wifiOn = wifi?.powerOn()
        if s.link == ConnectionTest.Link.wifi.rawValue, let interface, let w = CWWiFiClient.shared().interface(withName: interface) { read(w, into: &s) }
        // A cable and Direct Wireless have no router between the two.
        if s.link == ConnectionTest.Link.wifi.rawValue || s.link == ConnectionTest.Link.ethernet.rawValue {
            let over = await PathOnce.read(s.link == ConnectionTest.Link.wifi.rawValue ? .wifi : .wiredEthernet)
            if let router = PathOnce.router(over) {
                let index = over?.availableInterfaces.first { $0.name == interface }?.index
                if let (ms, sent) = await RouterPing.run(router, interface: index) {
                    s.router = ConnectionTest.Trips(ms, sent: sent)
                    s.routerSilent = s.router == nil ? true : nil
                }
            }
        }
        return s
    }

    /// Sill for Mac's version with its build, "0.7.1 (3197)", as a device says its own; nil from a host that has none.
    static func app(_ version: String?) -> String? {
        version.map { $0 + ((Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).map { " (\($0))" } ?? "") }
    }

    static func heat(_ t: ProcessInfo.ThermalState) -> String {
        switch t {
        case .nominal: return "normal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "normal"
        }
    }

    /// macOS gives an app all of this without location access; the network's name, which needs it, is not asked for.
    private static func read(_ w: CWInterface, into s: inout ConnectionTest.Side) {
        let mode = w.activePHYMode().rawValue         // 4: 802.11n … 7: 802.11be, the generations' own numbers
        s.wifi = (4...8).contains(mode) ? mode : nil
        if let c = w.wlanChannel() {
            s.channel = c.channelNumber
            switch c.channelBand {
            case .band2GHz: s.band = "2.4"
            case .band5GHz: s.band = "5"
            case .band6GHz: s.band = "6"
            default: break
            }
            s.width = [1: 20, 2: 40, 3: 80, 4: 160][c.channelWidth.rawValue]
        }
        let rate = w.transmitRate(), signal = w.rssiValue(), noise = w.noiseMeasurement()
        s.rate = rate > 0 ? Int(rate.rounded()) : nil
        s.signal = signal < 0 ? signal : nil
        s.noise = noise < 0 ? noise : nil
    }
}

/// The test's own moving picture (docs/connection-test-plan.md): for some seconds the stream's running encoder is fed this in
/// place of the capture, at the stream's size and rate, so the test never opens an encoder of its own and measures the one that
/// streams. A page of lines that scrolls, as a person's screen does, made here and nothing of the Mac's, with the time it was
/// drawn in its corner (LatencyCode), which the device reads to say how long a picture takes to its screen. The capture goes on
/// meanwhile and its frames are kept back, the newest one given to the encoder at the end, so a still window's picture is back at
/// once. The Mac's own screen shows none of it.
///
/// `holds` runs on the capture's queue, the drawing on its own; what they share is under `lock`. While no test runs, a frame
/// costs one look at a Bool.
final class ConnectionTestPicture: @unchecked Sendable {
    private let lock = NSLock()
    private var running = false
    private var kept: CVPixelBuffer?
    private var done: ((_ fed: Int, _ seconds: Double, _ whole: Bool) -> Void)?
    private var encoder: HEVCEncoder?

    private let queue = DispatchQueue(label: "sill.connection-test.picture", qos: .userInteractive)
    // On `queue`.
    private var timer: DispatchSourceTimer?
    private var page: Page?
    private var pool: CVPixelBufferPool?
    private var fed = 0
    private var began = 0.0

    /// A captured frame: true while the test's picture is in its place.
    func holds(_ frame: CVPixelBuffer) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard running else { return false }
        kept = frame
        return true
    }

    var isRunning: Bool { lock.lock(); defer { lock.unlock() }; return running }

    /// Feeds `encoder` for `seconds`, then calls `finished` on any thread with the frames it drew, the time they took and
    /// whether that was all of it; false when one runs already.
    func start(_ encoder: HEVCEncoder, fps: Int, seconds: Double, finished: @escaping (_ fed: Int, _ seconds: Double, _ whole: Bool) -> Void) -> Bool {
        lock.lock()
        guard !running else { lock.unlock(); return false }
        running = true
        kept = encoder.lastPicture
        done = finished
        self.encoder = encoder
        lock.unlock()
        queue.async { [self] in
            let width = encoder.width, height = encoder.height
            let attributes: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                                               kCVPixelBufferWidthKey: width, kCVPixelBufferHeightKey: height,
                                               kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
            page = Page(width: width, height: height)
            fed = 0
            began = ProcessInfo.processInfo.systemUptime
            let step = 1 / Double(max(fps, 1))
            let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
            t.schedule(deadline: .now(), repeating: step, leeway: .milliseconds(1))
            t.setEventHandler { [weak self] in
                guard let self else { return }
                if ProcessInfo.processInfo.systemUptime - self.began >= seconds { self.stop(whole: true); return }
                self.draw(fps: fps)
            }
            timer = t
            t.resume()
        }
        return true
    }

    /// Ends it now, wherever it is. `givesBack`: the kept frame goes to the encoder (not when the stream itself is ending).
    func stop(givesBack: Bool = true) { stop(whole: false, givesBack: givesBack) }

    private func stop(whole: Bool, givesBack: Bool = true) {
        lock.lock()
        guard running else { lock.unlock(); return }
        running = false
        let frame = kept, encoder = self.encoder, finished = done
        kept = nil; self.encoder = nil; done = nil
        lock.unlock()
        queue.async { [self] in
            timer?.cancel(); timer = nil
            let drawn = fed, took = ProcessInfo.processInfo.systemUptime - began
            page = nil; pool = nil
            if givesBack, let frame { encoder?.encode(frame, pts: CMClockGetTime(CMClockGetHostTimeClock())); encoder?.requestKeyframe() }
            finished?(drawn, began > 0 ? took : 0, whole)
            began = 0
        }
    }

    /// On `queue`.
    private func draw(fps: Int) {
        guard isRunning, let pool, let page else { return }
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let frame = made else { return }
        CVPixelBufferLockBaseAddress(frame, [])
        page.draw(into: frame, scrolled: fed * max(1, page.height / (2 * max(fps, 1))), at: Date().timeIntervalSince1970)
        CVPixelBufferUnlockBaseAddress(frame, [])
        fed += 1
        lock.lock(); let encoder = running ? self.encoder : nil; lock.unlock()
        encoder?.encode(frame, pts: CMClockGetTime(CMClockGetHostTimeClock()))
    }

    /// Lines of grey words on a light ground, half as tall again as the frame, the same every time.
    struct Page {
        let width: Int, height: Int, rows: Int
        private let luma: [UInt8]
        /// The code's square in pixels, and where its white begins.
        let square: Int

        init(width: Int, height: Int) {
            self.width = width; self.height = height
            let line = max(12, height / 60)
            rows = max(1, height * 3 / 2 / line) * line
            square = max(8, min(width / 40, height / 12))
            var out = [UInt8](repeating: 236, count: width * rows)
            var state: UInt64 = 0x5111_C0DE
            func next(_ n: Int) -> Int { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int(state >> 33) % max(1, n) }
            for top in stride(from: 0, to: rows, by: line) where next(9) > 0 {
                var x = line * 2
                let end = width - line * 2 - next(width / 3 + 1)
                while x < end {
                    let word = line / 2 + next(line * 4), shade = UInt8(40 + next(60))
                    for y in (top + line / 4)..<(top + line * 3 / 4) {
                        // Letters: every other few pixels dark.
                        for i in x..<min(end, x + word) where (i / max(2, line / 6) + y / max(2, line / 5)) % 3 != 0 { out[y * width + i] = shade }
                    }
                    x += word + line / 2
                }
            }
            luma = out
        }

        func draw(into frame: CVPixelBuffer, scrolled: Int, at wall: Double) {
            guard CVPixelBufferGetWidthOfPlane(frame, 0) == width, CVPixelBufferGetHeightOfPlane(frame, 0) == height,
                  let y = CVPixelBufferGetBaseAddressOfPlane(frame, 0), let uv = CVPixelBufferGetBaseAddressOfPlane(frame, 1) else { return }
            let stride = CVPixelBufferGetBytesPerRowOfPlane(frame, 0)
            luma.withUnsafeBytes { from in
                for row in 0..<height { memcpy(y + row * stride, from.baseAddress! + (row + scrolled) % rows * width, width) }
            }
            memset(uv, 128, CVPixelBufferGetBytesPerRowOfPlane(frame, 1) * CVPixelBufferGetHeightOfPlane(frame, 1))
            // The time, white all round it.
            let code = LatencyCode.squares(LatencyCode.reading(at: wall, taps: 0, tapAge: nil, toRefresh: nil))
            let white = (LatencyCode.columns + 2) * square
            guard white <= width, (LatencyCode.rows + 2) * square <= height else { return }
            for row in 0..<(LatencyCode.rows + 2) * square { memset(y + row * stride, 235, white) }
            for (r, line) in code.enumerated() {
                for py in (r + 1) * square..<(r + 2) * square {
                    for (c, black) in line.enumerated() where black { memset(y + py * stride + (c + 1) * square, 20, square) }
                }
            }
        }
    }
}
