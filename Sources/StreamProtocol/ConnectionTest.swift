import Foundation

/// Connection Test (docs/connection-test-plan.md; Noah, 2026-12-23: "a detailed connection test right into settings, test each
/// machines individual internet/wifi connection and connection to each other … Basically stats for nerds in a benchmark
/// form"): what one test measured (`Report`), what it means (`findings`, `verdict`, `overall`), and how much it may send and
/// how long it may take (`Limits`). Its words are ConnectionTestWords.swift's, its messages ConnectionTestWire.swift's.
///
/// Both apps show the same report, so both read these rules. Nothing here knows a person's name for anything, a network's name
/// or an address: a report holds figures, and three strings checked by their form (`Side.cleanModel`, `cleanVersion`).
///
/// Pure: Foundation and this module's QualityPreset (Tests/checks/connection-test).
public enum ConnectionTest {
    // MARK: What was measured

    /// Round trips: the middle one, the worst, how much they varied, in milliseconds to a tenth, and how many of those sent
    /// never came back.
    public struct Trips: Codable, Equatable, Sendable {
        public var middle: Double
        /// The one nine in ten are under.
        public var most: Double
        public var worst: Double
        public var jitter: Double
        public var sent: Int
        public var lost: Int

        public init(middle: Double, most: Double, worst: Double, jitter: Double, sent: Int, lost: Int) {
            self.middle = middle; self.most = most; self.worst = worst; self.jitter = jitter; self.sent = sent; self.lost = lost
        }

        /// From the milliseconds each took, in the order they were sent; nil when none came back.
        public init?(_ ms: [Double], sent: Int) {
            let good = ms.filter { $0.isFinite && $0 >= 0 }
            guard !good.isEmpty else { return nil }
            let s = good.sorted(), mid = s.count / 2
            let steps = zip(good, good.dropFirst()).map { abs($1 - $0) }
            middle = ConnectionTest.tenth(s.count % 2 == 1 ? s[mid] : (s[mid - 1] + s[mid]) / 2)
            most = ConnectionTest.tenth(s[max(0, Int((Double(s.count) * 0.9).rounded(.up)) - 1)])
            worst = ConnectionTest.tenth(s[s.count - 1])
            jitter = ConnectionTest.tenth(steps.isEmpty ? 0 : steps.reduce(0, +) / Double(steps.count))
            self.sent = max(sent, good.count)
            lost = max(0, sent - good.count)
        }

        /// Nil unless every figure is one a clock can give.
        func cleaned() -> Trips? {
            [middle, most, worst, jitter].allSatisfy { real($0) != nil } && (1...100_000).contains(sent) && (0...sent).contains(lost) ? self : nil
        }

        /// The share that never came back, 0…1.
        public var lostShare: Double { sent > 0 ? Double(lost) / Double(sent) : 0 }
    }

    /// One machine: its link, its way to the router, and itself. Every field left out where it is not known, never 0 or a guess;
    /// the words are strings, so a later one is read as "not known" and never fails an older reader.
    public struct Side: Codable, Equatable, Sendable {
        public init() {}
        /// `Link`'s raw value.
        public var link: String?
        /// Wi-Fi's generation: 4, 5, 6, 7.
        public var wifi: Int?
        /// Wi-Fi's band in GHz: "2.4", "5", "6" (the Mac's; iOS gives none).
        public var band: String?
        public var channel: Int?
        /// The channel's width in MHz.
        public var width: Int?
        /// The Wi-Fi's own rate in Mb/s, its signal and its noise in dBm (the Mac's; iOS gives none).
        public var rate: Int?
        public var signal: Int?
        public var noise: Int?
        /// A cable's or an Ethernet port's speed in Mb/s.
        public var speed: Int?
        /// iOS's or macOS's own word for the link: "good", "moderate", "minimal".
        public var quality: String?
        /// "5G", "LTE", "3G".
        public var cellular: String?
        /// Pings to the router. `routerSilent`: it was asked and never answered, which some routers never do.
        public var router: Trips?
        public var routerSilent: Bool?
        public var lowPower: Bool?
        /// "normal", "fair", "serious", "critical".
        public var heat: String?
        /// The test's own way ran through a VPN.
        public var vpn: Bool?
        /// The system says it has a way to the internet.
        public var online: Bool?
        /// Low Data Mode is on for its network.
        public var lowData: Bool?
        /// The Mac's: Direct Wireless Connection is on, its Wi-Fi is on while the link is another, and what its firewall does
        /// ("off", "allows", "blocks").
        public var directWireless: Bool?
        public var wifiOn: Bool?
        public var firewall: String?
        /// "iPhone19,4" or "Mac16,10", the system's version, Sill's version.
        public var model: String?
        public var system: String?
        public var app: String?

        /// A model identifier, or nil: letters, digits, a comma, digits. Never a name a person gave.
        public static func cleanModel(_ s: String?) -> String? {
            guard let s, s.count <= 24, s.range(of: #"^[A-Za-z]+[0-9]+,[0-9]+$"#, options: .regularExpression) != nil else { return nil }
            return s
        }

        /// A version, or nil: one to three numbers of up to three digits, and a build in brackets ("0.8.0 (4)"). Four numbers
        /// would be an address.
        public static func cleanVersion(_ s: String?) -> String? {
            guard let s, s.count <= 24, s.range(of: #"^[0-9]{1,3}(\.[0-9]{1,3}){0,2}( \([0-9.]{1,8}\))?$"#, options: .regularExpression) != nil else { return nil }
            return s
        }

        /// What came from the other machine, held to its form: every number one that can be, every word one a person may read.
        public func cleaned() -> Side {
            var s = self
            s.model = Self.cleanModel(model); s.system = Self.cleanVersion(system); s.app = Self.cleanVersion(app)
            if !["2.4", "5", "6"].contains(band) { s.band = nil }
            if !["5G", "LTE", "3G"].contains(cellular) { s.cellular = nil }
            s.wifi = whole(wifi, 1...9); s.channel = whole(channel, 1...999); s.width = whole(width, 1...999)
            s.rate = whole(rate, 1...1_000_000); s.speed = whole(speed, 1...1_000_000)
            s.signal = whole(signal, -200 ... -1); s.noise = whole(noise, -200 ... -1)
            s.router = router?.cleaned()
            return s
        }
    }

    public enum Link: String, CaseIterable, Sendable { case wifi, ethernet, cable, cellular, direct }

    /// The way between the two.
    public struct Between: Codable, Equatable, Sendable {
        public init() {}
        public var trips: Trips?
        /// The same while the test's picture ran.
        public var busy: Trips?
        /// What got through, in Mb/s: to the device, and to the Mac.
        public var down: Double?
        public var up: Double?
        /// Of what the Mac sent in its burst, the share TCP had to send again, in percent.
        public var resent: Double?
        /// The test's own way: cable, direct, Wi-Fi…, and whether the device was away from home.
        public var away: Bool?
    }

    /// The test's own moving picture, at the stream's size, rate and quality; from an older Mac, the stream as it came.
    public struct Picture: Codable, Equatable, Sendable {
        public init() {}
        public var width: Int?
        public var height: Int?
        /// What the Quality needs at this rate, in Mb/s, and the quality's bitrate at 60 frames a second.
        public var mbps: Int?
        public var bitrate: Int?
        public var software: Bool?
        /// Frames a second: what the Mac put in, and what this screen showed; or, where iOS does not say what it showed,
        /// what arrived (`arrivedOnly`).
        public var sent: Double?
        public var shown: Double?
        public var arrivedOnly: Bool?
        /// The stream's frame rate.
        public var fps: Int?
        public var encodeMs: Double?
        public var encodeMaxMs: Double?
        /// From the Mac drawing a picture to this screen showing it, and what the two clocks leave open.
        public var toScreen: Double?
        public var give: Double?
        /// Even Motion's lead.
        public var lead: Double?

        /// As `Side.cleaned`.
        public func cleaned() -> Picture {
            var p = self
            p.width = whole(width, 1...100_000); p.height = whole(height, 1...100_000); p.fps = whole(fps, 1...1000)
            p.mbps = whole(mbps, 1...100_000); p.bitrate = whole(bitrate, 1...1_000_000_000)
            p.sent = real(sent); p.shown = real(shown); p.encodeMs = real(encodeMs); p.encodeMaxMs = real(encodeMaxMs)
            p.toScreen = real(toScreen); p.give = real(give); p.lead = real(lead)
            return p
        }
    }

    /// A figure of the other machine's as it may be counted with, or none: finite, not under 0, under ten million.
    static func real(_ v: Double?) -> Double? { v.flatMap { $0.isFinite && $0 >= 0 && $0 < 10_000_000 ? $0 : nil } }
    static func whole(_ v: Int?, _ range: ClosedRange<Int>) -> Int? { v.flatMap { range.contains($0) ? $0 : nil } }

    /// One test, as both machines keep it.
    public struct Report: Codable, Equatable, Sendable {
        /// Seconds since 1970.
        public var at: Double
        public var device = Side()
        /// Nil for a Mac that could not be asked (an older Sill for Mac), and `device` empty for the Mac's test of itself.
        public var mac: Side?
        public var between = Between()
        public var picture = Picture()
        /// Why the speeds and the picture were not tested (`Skip`'s raw values); nil: they were.
        public var speedSkip: String?
        public var pictureSkip: String?
        /// The Mac tested itself alone.
        public var macAlone: Bool?

        public init(at: Double) { self.at = at }

        public var away: Bool { between.away == true }

        /// A report that came from the other machine or from disk, held to its form.
        public func cleaned() -> Report {
            var r = self
            r.at = at.isFinite && abs(at) < 1e11 ? at : 0
            r.device = device.cleaned(); r.mac = mac?.cleaned(); r.picture = picture.cleaned()
            r.between.trips = between.trips?.cleaned(); r.between.busy = between.busy?.cleaned()
            r.between.down = ConnectionTest.real(between.down); r.between.up = ConnectionTest.real(between.up); r.between.resent = ConnectionTest.real(between.resent)
            return r
        }
    }

    /// Why a part was not tested. A later word an older reader does not know is `other`.
    public enum Skip: String, CaseIterable, Sendable {
        /// Another device streams from the Mac.
        case streaming
        case locked
        case recording
        /// A file, the camera or the microphone uses the connection.
        case busy
        /// Nothing streams, so there is no encoder to feed.
        case still
        /// Sill for Mac is from before the test.
        case older
        /// The person stopped it, the connection went, or no answer came.
        case stopped
        case other
        public static func read(_ s: String?) -> Skip? { s.map { Skip(rawValue: $0) ?? .other } }
    }

    // MARK: What it means

    /// Worse is later, so the worst of several is their greatest.
    public enum Verdict: Int, Comparable, Sendable {
        case good, fair, poor
        public static func < (a: Verdict, b: Verdict) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Part: String, CaseIterable, Sendable { case device, mac, between, picture, internet }

    /// What a verdict was read from.
    public enum Cause: Equatable, Sendable { case link, router, signal, quality, heat, firewall, trips, speed, frames, online }

    public struct Finding: Equatable, Sendable {
        public var cause: Cause
        public var verdict: Verdict
        public init(_ cause: Cause, _ verdict: Verdict) { self.cause = cause; self.verdict = verdict }
    }

    /// `v` against two limits: up to the first is good, up to the second fair.
    static func judge(_ v: Double, _ good: Double, _ fair: Double) -> Verdict { v <= good ? .good : v <= fair ? .fair : .poor }

    /// Everything a part's figures say, each judged; empty: nothing was measured, and the part is not judged.
    public static func findings(_ part: Part, _ r: Report) -> [Finding] {
        switch part {
        case .device: return side(r.device)
        case .mac: return r.mac.map(side) ?? []
        case .between:
            var out: [Finding] = []
            if let t = r.between.trips {
                out.append(Finding(.trips, max(r.away ? judge(t.middle, 40, 90) : judge(t.middle, 10, 30), judge(t.lostShare, 0.02, 0.1))))
            }
            if let share = need(r) { out.append(Finding(.speed, share < 0.5 ? .good : share <= LimitsOfFit.most ? .fair : .poor)) }
            return out
        case .picture:
            guard let sent = r.picture.sent, let shown = r.picture.shown, sent > 0 else { return [] }
            let share = shown / sent
            return [Finding(.frames, share >= 0.97 ? .good : share >= 0.9 ? .fair : .poor)]
        case .internet:
            let said = [r.macAlone == true ? nil : r.device.online, r.mac?.online].compactMap { $0 }
            guard !said.isEmpty else { return [] }
            return [Finding(.online, said.allSatisfy { $0 } ? .good : .poor)]
        }
    }

    /// A machine's own findings. The router is judged by the ninth of ten: the middle one can be quick while a radio that leaves
    /// its channel for moments keeps every tenth waiting (docs/steps/2026-09-22-trackpad-stutter.md). One that never answers
    /// pings is not judged.
    static func side(_ s: Side) -> [Finding] {
        var out: [Finding] = []
        if Link(rawValue: s.link ?? "") != nil { out.append(Finding(.link, .good)) }
        if let t = s.router { out.append(Finding(.router, max(judge(t.middle, 10, 30), judge(t.most, 25, 60), judge(t.lostShare, 0.05, 0.15)))) }
        if s.link == Link.wifi.rawValue, let signal = s.signal { out.append(Finding(.signal, judge(Double(-signal), 67, 75))) }
        switch s.quality {
        case "good": out.append(Finding(.quality, .good))
        case "moderate": out.append(Finding(.quality, .fair))
        case "minimal": out.append(Finding(.quality, .poor))
        default: break
        }
        switch s.heat {
        case "serious": out.append(Finding(.heat, .fair))
        case "critical": out.append(Finding(.heat, .poor))
        default: break
        }
        if s.firewall == "blocks" { out.append(Finding(.firewall, .poor)) }
        return out
    }

    /// Nil: not judged.
    public static func verdict(_ part: Part, _ r: Report) -> Verdict? { findings(part, r).map(\.verdict).max() }

    /// What made a part as bad as it is, the first of the worst; nil for a good one.
    public static func cause(_ part: Part, _ r: Report) -> Cause? {
        guard let v = verdict(part, r), v > .good else { return nil }
        return findings(part, r).first { $0.verdict == v }?.cause
    }

    /// The share of what a link carries that a stream may need (LinkJudge.headroom, the link judge's own).
    enum LimitsOfFit { static let most = 0.7 }

    /// What the stream needs of what got through to the device; nil unless both are known.
    public static func need(_ r: Report) -> Double? {
        guard let need = r.picture.mbps, let down = r.between.down, down > 0 else { return nil }
        return Double(need) / down
    }

    /// Whether the internet counts for the whole: away from home alone. At home the picture never touches it.
    public static func counts(_ part: Part, _ r: Report) -> Bool { part != .internet || r.away }

    public struct Overall: Equatable, Sendable {
        public var verdict: Verdict
        /// The part to blame for one that is not good: the first of the worst in the order a trouble travels (a machine's link,
        /// then the way between them, then the picture); of the two machines the one farther from the router.
        public var weak: Part?
        /// Something was not tested.
        public var partly: Bool
        public init(verdict: Verdict, weak: Part?, partly: Bool) { self.verdict = verdict; self.weak = weak; self.partly = partly }
    }

    /// Nil: nothing at all was judged.
    public static func overall(_ r: Report) -> Overall? {
        let judged = Part.allCases.compactMap { p in counts(p, r) ? verdict(p, r).map { (p, $0) } : nil }
        guard let worst = judged.map(\.1).max() else { return nil }
        let partly = r.macAlone != true && (r.speedSkip != nil || r.pictureSkip != nil || r.mac == nil)
        guard worst > .good else { return Overall(verdict: worst, weak: nil, partly: partly) }
        let bad = judged.filter { $0.1 == worst }.map(\.0)
        var weak = bad.first
        if bad.contains(.device), bad.contains(.mac) {
            weak = (r.mac?.router?.most ?? 0) >= (r.device.router?.most ?? 0) ? .mac : .device
        } else if weak != .device, weak != .mac, r.away, bad.contains(.internet) {
            weak = .internet
        }
        return Overall(verdict: worst, weak: weak, partly: partly)
    }

    /// The best quality below the running one that fits what got through at this rate; nil when none does, or nothing says.
    public static func fits(_ r: Report) -> QualityPreset? {
        guard let bitrate = r.picture.bitrate, let fps = r.picture.fps, let down = r.between.down else { return nil }
        return QualityPreset.allCases.filter {
            $0.rawValue < bitrate && Double($0.rawValue) * Double(max(fps, 1)) / 60 <= down * 1_000_000 * LimitsOfFit.most
        }.max { $0.rawValue < $1.rawValue }
    }

    /// The Frame Rate to go down to where no lower quality fits: the fastest of `rates` (those the Mac takes) under the running
    /// one and over 60 at which the running quality fits what got through, by the same share as `fits`; else 60.
    public static func rateThatFits(_ r: Report, of rates: [Int]) -> Int {
        guard let bitrate = r.picture.bitrate, let fps = r.picture.fps, let down = r.between.down else { return 60 }
        return rates.filter {
            $0 > 60 && $0 < fps && Double(bitrate) * Double($0) / 60 <= down * 1_000_000 * LimitsOfFit.most
        }.max() ?? 60
    }

    /// The fastest of `rates` under the running one and over 60 that the Mac's encoder held by this test's own figure: a frame
    /// took it no longer than there is for one at that rate (11.1 ms at 90 fps). Nil when none, or the figure is not known.
    public static func rateTheEncoderHolds(_ r: Report, of rates: [Int]) -> Int? {
        guard let e = r.picture.encodeMs, e > 0, let fps = r.picture.fps else { return nil }
        return rates.filter { $0 > 60 && $0 < fps && e <= 1000 / Double($0) }.max()
    }

    /// The Mac's own Wi-Fi carried the test, which Direct Wireless Connection takes off its channel for moments.
    public static func directWirelessCosts(_ r: Report) -> Bool {
        r.mac?.directWireless == true && r.mac?.link == Link.wifi.rawValue
    }

    static func tenth(_ v: Double) -> Double { (v * 10).rounded() / 10 }

    // MARK: How long and how much

    /// What a test takes: seconds, and bytes at most, far less away from home, where they are the person's data. The Mac holds
    /// its own to these whatever a device asks.
    public enum Limits {
        public static let trips = 50
        public static let tripGap = 0.1
        public static let routerPings = 20
        public static let routerGap = 0.05
        public static let burst = 2.0
        public static let picture = 8.0
        /// What the test shows it takes, the waits between its steps in it.
        public static let total = 20.0
        /// The Mac ends a test that is not over by then, or whose device has said nothing for `quiet`.
        public static let mostSeconds = 45.0
        public static let quiet = 12.0
        public static func burstBytes(away: Bool, up: Bool) -> Int { away ? (up ? 5_000_000 : 8_000_000) : 100_000_000 }
        /// The picture's seconds at `mbps`: fewer where eight would send more than it may.
        public static func pictureSeconds(mbps: Int, away: Bool) -> Double {
            let bits = (away ? 12_000_000.0 : 100_000_000.0) * 8
            return min(picture, max(1, (bits / (Double(max(mbps, 1)) * 1_000_000)).rounded(.down)))
        }
        /// The most a whole test sends either way.
        public static func most(away: Bool) -> Int { burstBytes(away: away, up: false) + burstBytes(away: away, up: true) + (away ? 12_000_000 : 100_000_000) }
        /// One piece of padding, and how much of it may wait in a connection: 50 ms of what goes through, so the picture's own
        /// queue rules never see a backlog and Stop is quick.
        public static let piece = 64 * 1024
        public static func waiting(bytesPerSecond: Double) -> Int { min(1 << 20, max(4 * piece, Int(bytesPerSecond * 0.05))) }
    }

    /// What came of a burst: its speed once it runs, the first of it left out (TCP begins slowly).
    public struct Burst: Equatable, Sendable {
        private var began: Double?
        private var marks: [(at: Double, bytes: Int)] = []
        public private(set) var bytes = 0
        static let least = 0.01
        public init() {}
        public static func == (a: Burst, b: Burst) -> Bool { a.bytes == b.bytes && a.began == b.began }

        /// `count` bytes were here at `at` (seconds of any steady clock).
        public mutating func came(_ count: Int, at: Double) {
            if began == nil { began = at }
            bytes += count
            marks.append((at, bytes))
        }

        /// Mb/s over the burst but its first half second (a quarter, of a shorter one); nil for too little to say. A hundredth of
        /// a second is enough: a burst ends at 100 MB, which the quickest cable carries in less than a twentieth.
        public var mbps: Double? {
            guard let began, let last = marks.last, last.at - began >= Self.least else { return nil }
            let from = began + min(0.5, (last.at - began) / 4)
            guard let start = marks.last(where: { $0.at <= from }), last.at > start.at, last.bytes > start.bytes else { return nil }
            return ConnectionTest.tenth(Double(last.bytes - start.bytes) * 8 / (last.at - start.at) / 1_000_000)
        }

        /// Mb/s of the last quarter second, for the line drawn while it runs.
        public func now(at: Double) -> Double? {
            guard let last = marks.last, let start = marks.last(where: { $0.at <= at - 0.25 }), last.at > start.at else { return nil }
            return Double(last.bytes - start.bytes) * 8 / (last.at - start.at) / 1_000_000
        }
    }
}
