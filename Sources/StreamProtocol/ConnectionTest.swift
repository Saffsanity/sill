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
        /// The Mac's radio leaves this session's Wi-Fi channel for moments, as macOS says while the test runs: peer-to-peer Wi-Fi is on,
        /// its channels are others, and the device's round trips jumped as the test began (RadioAir, RoundTripJumps). Nil: not so,
        /// or not known.
        public var radioLeaves: Bool?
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
        /// Frames a second, each over the picture's steady seconds (`pace`): what the Mac put in, what its encoder made of it,
        /// what arrived, and what this screen showed; or, where iOS does not say what it showed, what arrived (`arrivedOnly`).
        public var sent: Double?
        public var encoded: Double?
        public var arrived: Double?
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
        /// The slowest of the steady seconds.
        public var slowest: Double?
        /// The first whole second, told apart: the frames shown (or arrived) and the encoder's time a frame.
        public var first: Double?
        public var firstMs: Double?
        /// The stream runs at Standard resolution already, and with Prioritize Encoding Speed.
        public var standard: Bool?
        public var prioritized: Bool?

        /// As `Side.cleaned`.
        public func cleaned() -> Picture {
            var p = self
            p.width = whole(width, 1...100_000); p.height = whole(height, 1...100_000); p.fps = whole(fps, 1...1000)
            p.mbps = whole(mbps, 1...100_000); p.bitrate = whole(bitrate, 1...1_000_000_000)
            p.sent = real(sent); p.shown = real(shown); p.encodeMs = real(encodeMs); p.encodeMaxMs = real(encodeMaxMs)
            p.toScreen = real(toScreen); p.give = real(give); p.lead = real(lead)
            p.encoded = real(encoded); p.arrived = real(arrived); p.slowest = real(slowest); p.first = real(first); p.firstMs = real(firstMs)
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
        /// The picture ended before it was steady (`Limits.settle`), and what came until then says nothing of what lasts.
        case short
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
        case .device: return side(r.device, .device, r)
        case .mac: return r.mac.map { side($0, .mac, r) } ?? []
        case .between:
            var out: [Finding] = []
            if let t = tripsJudged(r) { out.append(Finding(.trips, judge(trips: t, away: r.away))) }
            if let v = speedJudged(r) { out.append(Finding(.speed, v)) }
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

    /// The round trips as they are judged: how long by the still ones, which is how late a key or a click shows; how even, and how
    /// many came back, by those while the picture moved, where one was measured. A radio that dozes between a still picture's few
    /// messages makes the still ones jump, and no motion ever sees it.
    static func tripsJudged(_ r: Report) -> Trips? {
        guard var t = r.between.trips else { return nil }
        if verdict(.picture, r) != nil, let busy = r.between.busy { t.most = busy.most; t.worst = max(busy.worst, t.middle); t.sent = busy.sent; t.lost = busy.lost }
        return t
    }

    /// What the Quality needs of what gets through, by what it cost: nothing where the picture came whole or its frames went
    /// elsewhere, however little room is left (Noah, 2026-12-24: Fair at 300 of 500 Mbps with every frame there); by its share
    /// where frames were lost on the way. Where no picture was measured the share is all there is: fair past the link judge's own,
    /// poor where the Quality cannot fit at all. Nil: not known.
    static func speedJudged(_ r: Report) -> Verdict? {
        guard let share = need(r) else { return nil }
        guard verdict(.picture, r) != nil else { return judge(share, LimitsOfFit.most, 1) }
        guard limit(r) == .way else { return .good }
        return share < 0.5 ? .good : share <= LimitsOfFit.most ? .fair : .poor
    }

    /// More than one never came back, and more than the limit's share: the last one sent may still be under way at the end.
    static func judge(lost t: Trips) -> Verdict { t.lost < 2 ? .good : judge(t.lostShare, 0.02, 0.1) }

    /// The round trips between the two: long, jumpy (the ninth of ten) or lost.
    static func judge(trips t: Trips, away: Bool) -> Verdict {
        max(away ? judge(t.middle, 40, 90) : judge(t.middle, 10, 30), away ? judge(t.most, 90, 180) : judge(t.most, 25, 60), judge(lost: t))
    }

    /// The router's pings. Judged by the ninth of ten too: the middle one can be quick while a radio that leaves its channel for
    /// moments keeps every tenth waiting (docs/steps/2026-09-22-trackpad-stutter.md).
    static func judge(router t: Trips) -> Verdict { max(judge(t.middle, 10, 30), judge(t.most, 25, 60), judge(t.lostShare, 0.05, 0.15)) }

    /// The way between the two costs something that was measured: long, jumpy or lost round trips, frames lost on it, or, with no
    /// picture measured, too little room for the Quality. A word (iOS's "moderate"), a signal's strength and a router slow to
    /// answer pings are no trouble by themselves (Noah's first run, 2026-12-24: "Move the iPhone closer to the router." at 621 Mbps, 5.9 ms, 0 lost).
    static func wayCosts(_ r: Report) -> Bool {
        tripsJudged(r).map { judge(trips: $0, away: r.away) > .good } == true || (speedJudged(r) ?? .good) > .good || limit(r) == .way
    }

    /// Whether such a cost may be this machine's own link: its router is slow to it, or the other's is not.
    static func linkCosts(_ p: Part, _ r: Report) -> Bool {
        func slow(_ s: Side?) -> Bool { s?.router.map { judge(router: $0) > .good } == true }
        let own = p == .mac ? r.mac : r.device, other = p == .mac ? r.device : r.mac
        return wayCosts(r) && (slow(own) || !slow(other))
    }

    /// A machine's own findings, none that the figures contradict: the router's pings count where the way between the two costs
    /// something or was not measured, the signal likewise, the system's own word only with a cost, and heat unless the picture
    /// was measured and this machine did not hold it back. A router that never answers pings is not judged.
    static func side(_ s: Side, _ p: Part, _ r: Report) -> [Finding] {
        var out: [Finding] = []
        let unmeasured = r.between.trips == nil && need(r) == nil
        if Link(rawValue: s.link ?? "") != nil { out.append(Finding(.link, .good)) }
        if let t = s.router, unmeasured || wayCosts(r) { out.append(Finding(.router, judge(router: t))) }
        if s.link == Link.wifi.rawValue, let signal = s.signal, unmeasured || linkCosts(p, r) { out.append(Finding(.signal, judge(Double(-signal), 67, 75))) }
        if linkCosts(p, r) {
            switch s.quality {
            case "good": out.append(Finding(.quality, .good))
            case "moderate": out.append(Finding(.quality, .fair))
            case "minimal": out.append(Finding(.quality, .poor))
            default: break
            }
        }
        if heatCosts(p, r) {
            switch s.heat {
            case "serious": out.append(Finding(.heat, .fair))
            case "critical": out.append(Finding(.heat, .poor))
            default: break
            }
        }
        if s.firewall == "blocks" { out.append(Finding(.firewall, .poor)) }
        return out
    }

    private static func heatCosts(_ p: Part, _ r: Report) -> Bool {
        guard let picture = verdict(.picture, r) else { return true }
        guard picture > .good else { return false }
        switch limit(r) {
        case .mac?: return p == .mac
        case .way?, .device?: return p == .device
        case nil: return true
        }
    }

    /// Where the frames a picture lacks went.
    public enum Limit: Equatable, Sendable { case mac, way, device }

    /// What limits a picture that is not good: whichever loses the most frames of the Mac's encoder, the way and this device's
    /// screen. Nil for a good picture, and where the figures do not say (an older Sill for Mac).
    public static func limit(_ r: Report) -> Limit? {
        guard (verdict(.picture, r) ?? .good) > .good, let sent = r.picture.sent, let encoded = r.picture.encoded,
              let arrived = r.picture.arrived, let shown = r.picture.shown else { return nil }
        let lost: [(Limit, Double)] = [(.mac, sent - encoded), (.way, min(encoded, sent) - arrived), (.device, arrived - shown)]
        return lost.max { $0.1 < $1.1 }?.0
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
    /// took it no longer than there is for one at that rate (12.5 ms at 80 fps), and as many a second came out of it. Nil when
    /// none, or the figure is not known.
    public static func rateTheEncoderHolds(_ r: Report, of rates: [Int]) -> Int? {
        guard let e = r.picture.encodeMs, e > 0, let fps = r.picture.fps else { return nil }
        return rates.filter { $0 > 60 && $0 < fps && e <= 1000 / Double($0) && (r.picture.encoded ?? .infinity) >= 0.97 * Double($0) }.max()
    }

    /// The Mac's own Wi-Fi carried the test, which Direct Wireless Connection takes off its channel for moments, and something
    /// measured says so: the Mac's router slow to it, long or jumpy round trips, or frames lost on the way.
    public static func directWirelessCosts(_ r: Report) -> Bool {
        guard r.mac?.directWireless == true, r.mac?.link == Link.wifi.rawValue else { return false }
        return (verdict(.mac, r) ?? .good) > .good && cause(.mac, r) != .heat && cause(.mac, r) != .firewall
            || tripsJudged(r).map { judge(trips: $0, away: r.away) > .good } == true || limit(r) == .way
    }

    /// The Mac's Wi-Fi leaves the network for moments to talk to Apple devices nearby, as the Mac read of itself, and this test's own
    /// round trips or lost frames show it. Direct Wireless Connection, which does the same and can be turned off, comes first.
    public static func radioLeavesCosts(_ r: Report) -> Bool {
        guard !r.away, r.mac?.radioLeaves == true, r.mac?.link == Link.wifi.rawValue, !directWirelessCosts(r) else { return false }
        return tripsJudged(r).map { judge(trips: $0, away: false) > .good } == true || limit(r) == .way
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
        /// The picture's first seconds, told apart and never judged. An encoder that had a still picture takes two to three times
        /// as long for a frame until motion has lasted 1 to 2.5 s (Noah's Mac, 2026-12-24: 23 ms, then 7; the host gives a slow
        /// one a new session after 1.4 s at the soonest, EncoderSlowState).
        public static let settle = 3.0
        /// The fewest whole seconds after those that say what lasts.
        public static let steadySeconds = 2
        /// What the test shows it takes, the waits between its steps in it.
        public static let total = 20.0
        /// The Mac ends a test that is not over by then, or whose device has said nothing for `quiet`.
        public static let mostSeconds = 45.0
        public static let quiet = 12.0
        public static func burstBytes(away: Bool, up: Bool) -> Int { away ? (up ? 5_000_000 : 8_000_000) : 100_000_000 }
        /// At home enough for all its seconds at the highest Quality at 120 frames a second (300 Mbps).
        public static func pictureBytes(away: Bool) -> Int { away ? 12_000_000 : 300_000_000 }
        /// The picture's seconds at `mbps`: fewer where eight would send more than it may.
        public static func pictureSeconds(mbps: Int, away: Bool) -> Double {
            let bits = Double(pictureBytes(away: away)) * 8
            return min(picture, max(1, (bits / (Double(max(mbps, 1)) * 1_000_000)).rounded(.down)))
        }
        /// The most a whole test sends either way.
        public static func most(away: Bool) -> Int { burstBytes(away: away, up: false) + burstBytes(away: away, up: true) + pictureBytes(away: away) }
        /// One piece of padding, and how much of it may wait in a connection: 50 ms of what goes through, so the picture's own
        /// queue rules never see a backlog and Stop is quick.
        public static let piece = 64 * 1024
        public static func waiting(bytesPerSecond: Double) -> Int { min(1 << 20, max(4 * piece, Int(bytesPerSecond * 0.05))) }
    }

    // MARK: The picture's steady seconds

    /// One second of the test's picture as a machine closed it.
    public struct Second: Equatable, Sendable {
        /// When it closed, in seconds since the picture began.
        public var at: Double
        public var frames: Double
        /// A frame's time in the encoder, in milliseconds: the average and the longest.
        public var ms: Double?
        public var worstMs: Double?
        public init(at: Double, frames: Double, ms: Double? = nil, worstMs: Double? = nil) { self.at = at; self.frames = frames; self.ms = ms; self.worstMs = worstMs }
    }

    /// What some seconds come to: the middle one's frames and time a frame, the slowest one's frames, the longest frame.
    public struct Pace: Equatable, Sendable {
        public var frames: Double
        public var slowest: Double
        public var ms: Double?
        public var worstMs: Double?

        /// Nil for no seconds.
        init?(_ s: [Second]) {
            guard let least = s.map(\.frames).min() else { return nil }
            func middle(_ v: [Double]) -> Double {
                let v = v.sorted()
                return v.count % 2 == 1 ? v[v.count / 2] : (v[v.count / 2 - 1] + v[v.count / 2]) / 2
            }
            let times = s.compactMap(\.ms)
            frames = tenth(middle(s.map(\.frames))); slowest = tenth(least)
            ms = times.isEmpty ? nil : tenth(middle(times))
            worstMs = s.compactMap(\.worstMs).max().map(tenth)
        }
    }

    /// A picture of `length` seconds in two: its first whole second, and the steady ones, those that began `settle` or more
    /// after it did. The steady ones alone are judged; nil: fewer than `steadySeconds` of them.
    public static func pace(_ seconds: [Second], length: Double) -> (first: Pace?, steady: Pace?) {
        let whole = seconds.filter { $0.at >= 1 && $0.at <= length + 0.1 }
        let late = whole.filter { $0.at - 1 >= Limits.settle }
        return (Pace(Array(whole.prefix(1))), late.count >= Limits.steadySeconds ? Pace(late) : nil)
    }

    /// The Mac's seconds into its answer: its encoder's steady figures; a picture too short for those says only its first ones.
    public static func encoder(_ seconds: [Second], length: Double, into p: inout Picture) {
        let (first, steady) = pace(seconds, length: length)
        p.encodeMs = steady?.ms; p.encodeMaxMs = steady?.worstMs; p.encoded = steady.map { min($0.frames, p.sent ?? $0.frames) }
        p.firstMs = first?.ms
    }

    /// This device's seconds into the picture the Mac described: what arrived and, where iOS says it, what the screen showed.
    /// A picture too short to be steady counts if it came whole; if not, it says nothing (`Skip.short`, returned).
    public static func frames(arrived: [Second], shown: [Second]?, length: Double, into p: inout Picture) -> Skip? {
        let shownOrArrived = (shown ?? arrived).filter { $0.at >= 1 && $0.at <= length + 0.1 }
        let came = pace(arrived, length: length), seen = shown.map { pace($0, length: length) } ?? came
        // A second a hair longer than one counts no more than was sent.
        func held(_ v: Double) -> Double { min(v, p.sent ?? v) }
        p.arrivedOnly = shown == nil ? true : nil
        if let steady = seen.steady {
            p.arrived = came.steady.map { held($0.frames) }; p.shown = held(steady.frames); p.slowest = held(steady.slowest); p.first = seen.first.map { held($0.frames) }
            return nil
        }
        guard let first = Pace(shownOrArrived), let sent = p.sent, sent > 0, first.frames / sent >= 0.97 else { p.sent = nil; p.shown = nil; return .short }
        p.shown = held(first.frames)
        return nil
    }

    /// The first second where it is worth a word: under nine tenths of what lasts.
    public static func slowStart(_ p: Picture) -> Double? {
        guard let first = p.first, let shown = p.shown, first < 0.9 * shown else { return nil }
        return first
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
