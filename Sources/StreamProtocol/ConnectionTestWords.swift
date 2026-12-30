import Foundation

/// Connection Test's words (docs/connection-test-plan.md): what a person reads of a `ConnectionTest.Report`, the same on the
/// device and in Sill for Mac's Settings but for who is "this": the answer and its sentence, the way drawn between the two,
/// each part's line, what to do, every figure, and the text Copy Results puts on the clipboard, which has no name in it: it is
/// made for a `Viewer` that has none.
///
/// Pure (Tests/checks/connection-test).
public extension ConnectionTest {
    /// Who reads, and what the two machines are called there.
    struct Viewer: Equatable, Sendable {
        /// "This iPhone", or in Sill for Mac the device's name; "Mac mini", or there "This Mac".
        public var device: String
        public var mac: String
        /// The same inside a sentence: "this iPhone", "this Mac".
        public var deviceInside: Inside
        public var macInside: Inside
        /// The device reads.
        public var onDevice: Bool
        /// "iOS" or "iPadOS".
        public var system: String
        /// The Frame Rates the device's row has, so that no other is advised (SettingsChoices.even).
        public var frameRates = SettingsChoices.maxFPSBefore080

        /// A name as it stands inside a sentence, by what it does there: another language changes the words round it
        /// ("dieser Mac", "diesen Mac", "auf diesem Mac"), and a name as such stays the same everywhere.
        public struct Inside: Sendable, Equatable {
            /// Who does it: "this Mac keeps up".
            public var subject: String
            /// To whom it is done: "move this Mac closer".
            public var object: String
            /// After "to", "on", "of", "from", and where it owns something: "on this Mac", "this Mac’s cable".
            public var after: String
            public init(subject: String, object: String, after: String) { self.subject = subject; self.object = object; self.after = after }
            public init(name: String) { self.init(subject: name, object: name, after: name) }
        }

        /// On the device: `kind` is "iPhone" or "iPad".
        public static func device(_ kind: String, mac: String, frameRates: [Int] = SettingsChoices.maxFPSBefore080) -> Viewer {
            Viewer(device: String(localized: "This \(kind)"), mac: mac,
                   deviceInside: Inside(subject: String(localized: "this device (who does it)", defaultValue: "this \(kind)", comment: "“this iPad” as who does it: “60 fps: this iPad shows …”"),
                                        object: String(localized: "this device (to whom it is done)", defaultValue: "this \(kind)", comment: "“this iPad” as whom it is done to: “Move this iPad closer to the router.”"),
                                        after: String(localized: "this \(kind)")),
                   macInside: Inside(name: mac), onDevice: true, system: system(kind), frameRates: frameRates)
        }
        /// In Sill for Mac, with the device's name there.
        public static func mac(device: String, kind: String, frameRates: [Int] = SettingsChoices.maxFPSBefore080) -> Viewer {
            Viewer(device: device, mac: String(localized: "This Mac"), deviceInside: Inside(name: device),
                   macInside: Inside(subject: String(localized: "this Mac (who does it)", defaultValue: "this Mac", comment: "As who does it: “when this Mac is less busy”"),
                                     object: String(localized: "this Mac (to whom it is done)", defaultValue: "this Mac", comment: "As whom it is done to: “Let this Mac cool down.”"),
                                     after: String(localized: "this Mac", comment: "After “to”, “on”, “of”, “from”: “Turn off Low Power Mode on this Mac.”")),
                   onDevice: false, system: system(kind), frameRates: frameRates)
        }
        /// The copied text's: no name of either.
        public static func nobody(_ kind: String, frameRates: [Int] = SettingsChoices.maxFPSBefore080) -> Viewer {
            Viewer(device: kind, mac: String(localized: "Mac"),
                   deviceInside: Inside(subject: String(localized: "the device (who does it)", defaultValue: "the \(kind)", comment: "“the iPad” as who does it: “60 fps: the iPad shows …”"),
                                        object: String(localized: "the device (to whom it is done)", defaultValue: "the \(kind)", comment: "“the iPad” as whom it is done to: “Move the iPad closer to the router.”"),
                                        after: String(localized: "the device (after to, on, of)", defaultValue: "the \(kind)", comment: "“the iPad” after “to”, “on”, “of”, “from”: “Speed to the iPad”")),
                   macInside: Inside(subject: String(localized: "the Mac (who does it)", defaultValue: "the Mac", comment: "As who does it: “when the Mac is less busy”"),
                                     object: String(localized: "the Mac (to whom it is done)", defaultValue: "the Mac", comment: "As whom it is done to: “Let the Mac cool down.”"),
                                     after: String(localized: "the Mac (after to, on, of)", defaultValue: "the Mac", comment: "After “to”, “on”, “of”, “from”: “Speed to the Mac”")),
                   onDevice: false, system: system(kind), frameRates: frameRates)
        }
        private static func system(_ kind: String) -> String { kind == "iPad" ? "iPadOS" : "iOS" }
        /// The device's kind by its model identifier: "iPad" for one of those, else "iPhone".
        public static func kind(ofModel model: String?) -> String { model?.hasPrefix("iPad") == true ? "iPad" : "iPhone" }
    }

    enum Words {
        // MARK: Names of things

        public static let title = String(localized: "Connection Test")
        public static let start = String(localized: "Start Test")
        public static let again = String(localized: "Test Again")
        public static let stop = String(localized: "Stop")
        public static let copy = String(localized: "Copy Results")
        public static let copied = String(localized: "Copied")
        public static let copyNote = String(localized: "Copies every figure as text for a bug report, without names or addresses.")
        public static let allFigures = String(localized: "All Figures")
        public static let allFiguresNote = String(localized: "Every number, for nerds")
        public static let whatToDo = String(localized: "What to Do")
        public static let testing = String(localized: "Testing…")
        public static let skipped = String(localized: "Skipped")
        /// The slow link's warning on Settings' first screen.
        public static let fromWarning = String(localized: "Test Connection…")

        /// The row on Connection and Security.
        public static func rowNote(_ v: Viewer) -> String { String(localized: "How well \(v.deviceInside.subject) and \(v.macInside.subject) connect") }

        /// Under Start Test.
        public static func startNote(away: Bool, older: Bool, mac: String) -> String {
            if older { return String(localized: "Takes about 5 seconds. \(mac) has an older Sill, so only this side is tested.") }
            let mb = Limits.most(away: away) / 1_000_000
            return away ? String(localized: "Takes about 20 seconds; the picture pauses meanwhile. Away from home it uses up to \(mb) MB of data.")
                        : String(localized: "Takes about 20 seconds; the picture pauses meanwhile. It sends up to \(mb) MB over your own network, nothing over the internet.")
        }
        public static func runningNote(mac: String) -> String {
            String(localized: "The picture is paused and comes back when the test ends. Nothing on \(mac)’s own screen changes.")
        }
        public static let cellularTitle = String(localized: "Test over cellular data?")
        public static let cellularNote = String(localized: "The test uses up to \(Limits.most(away: true) / 1_000_000) MB.")
        public static let cellularGo = String(localized: "Test (button)", defaultValue: "Test", comment: "The button that starts the test over cellular data")

        public static func seconds(left: Double) -> String {
            let n = max(1, Int(left.rounded(.up)))
            return n == 1 ? String(localized: "1 second left") : String(localized: "\(n) seconds left")
        }

        /// The steps as they run.
        public enum Running: String, CaseIterable, Sendable { case links, trips, down, up, picture }
        public static func running(_ s: Running, _ v: Viewer) -> String {
            switch s {
            case .links: return String(localized: "The two links")
            case .trips: return String(localized: "Round trips")
            case .down: return String(localized: "Speed to \(v.deviceInside.after)")
            case .up: return String(localized: "Speed to \(v.macInside.after)")
            case .picture: return String(localized: "A moving picture")
            }
        }

        /// "Good"; what was not judged: "Skipped". `of`: the part it is said of, nil for the whole connection: another
        /// language has a word for each ("Bonne" connexion, "Bon" Mac).
        public static func word(_ v: Verdict?, of part: Part? = nil) -> String {
            switch (v, part) {
            case (.good?, .device?), (.good?, .mac?): return String(localized: "Good (a device or Mac)", defaultValue: "Good", comment: "Said of the iPhone’s, iPad’s or Mac’s own link, under its name: “This iPad: Good”")
            case (.good?, .picture?): return String(localized: "Good (the picture)", defaultValue: "Good", comment: "Said of the picture: “The Picture: Good”")
            case (.good?, .internet?): return String(localized: "Good (the internet)", defaultValue: "Good", comment: "Said of the internet: “Internet: Good”")
            case (.good?, _): return String(localized: "Good", comment: "Said of the connection, as a whole or between the two: “Connection Test: Good”")
            case (.fair?, .device?), (.fair?, .mac?): return String(localized: "Fair (a device or Mac)", defaultValue: "Fair", comment: "Said of the iPhone’s, iPad’s or Mac’s own link, under its name: “This iPad: Fair”")
            case (.fair?, .picture?): return String(localized: "Fair (the picture)", defaultValue: "Fair", comment: "Said of the picture: “The Picture: Fair”")
            case (.fair?, .internet?): return String(localized: "Fair (the internet)", defaultValue: "Fair", comment: "Said of the internet: “Internet: Fair”")
            case (.fair?, _): return String(localized: "Fair", comment: "Said of the connection, as a whole or between the two: “Connection Test: Fair”")
            case (.poor?, .device?), (.poor?, .mac?): return String(localized: "Poor (a device or Mac)", defaultValue: "Poor", comment: "Said of the iPhone’s, iPad’s or Mac’s own link, under its name: “This iPad: Poor”")
            case (.poor?, .picture?): return String(localized: "Poor (the picture)", defaultValue: "Poor", comment: "Said of the picture: “The Picture: Poor”")
            case (.poor?, .internet?): return String(localized: "Poor (the internet)", defaultValue: "Poor", comment: "Said of the internet: “Internet: Poor”")
            case (.poor?, _): return String(localized: "Poor", comment: "Said of the connection, as a whole or between the two: “Connection Test: Poor”")
            case (nil, _): return skipped
            }
        }

        public static func part(_ p: Part, _ v: Viewer) -> String {
            switch p {
            case .device: return v.device
            case .mac: return v.mac
            case .between: return String(localized: "Between Them")
            case .picture: return String(localized: "The Picture")
            case .internet: return String(localized: "Internet")
            }
        }

        // MARK: Figures

        /// "4 ms", "0.8 ms" under two.
        static func ms(_ v: Double) -> String { v < 2 ? "\(number(v)) ms" : "\(Int(v.rounded())) ms" }
        /// "412", "8.5" under ten.
        static func number(_ v: Double) -> String { v < 10 ? "\(tenth(v))".replacingOccurrences(of: ".0", with: "") : "\(Int(v.rounded()))" }
        /// "1 Gb/s", "2.5 Gb/s", "480 Mb/s".
        static func speed(_ mbps: Int) -> String {
            mbps >= 1000 ? "\("\(Double(mbps) / 1000)".replacingOccurrences(of: ".0", with: "")) Gb/s" : "\(mbps) Mb/s"
        }
        private static func plural(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? one : many }

        /// "Pro at 120 fps", by the quality's bitrate and the stream's rate.
        static func quality(_ p: Picture) -> String? {
            guard let bitrate = p.bitrate, let fps = p.fps else { return nil }
            return String(localized: "\(QualityPreset.name(forBitrate: bitrate)) at \(fps) fps")
        }

        /// "Ethernet, 1 Gb/s": what belongs together, with the language's own comma.
        private static func listed(_ parts: [String?]) -> String {
            parts.compactMap { $0 }.joined(separator: String(localized: "ListSeparator", defaultValue: ", ", comment: "Between the items of a list but the last two"))
        }

        /// A machine's link: "Wi‑Fi 6", "5 GHz Wi‑Fi", "Ethernet, 1 Gb/s", "USB cable, 480 Mb/s", "5G", "Direct Wireless".
        /// `short`: without its speed.
        static func link(_ s: Side, short: Bool = false) -> String? {
            switch s.link.flatMap(Link.init(rawValue:)) {
            case .wifi?:
                if let g = s.wifi, s.band == nil { return String(localized: "Wi\u{2011}Fi \(g)") }
                return s.band.map { String(localized: "\($0) GHz Wi\u{2011}Fi") } ?? String(localized: "Wi\u{2011}Fi")
            case .ethernet?: return listed([String(localized: "Ethernet"), short ? nil : s.speed.map(speed)])
            case .cable?: return listed([String(localized: "USB cable"), short ? nil : s.speed.map(speed)])
            case .cellular?: return s.cellular ?? String(localized: "Cellular")
            case .direct?: return String(localized: "Direct Wireless")
            case nil: return nil
            }
        }

        /// While the test runs: "Wi‑Fi 6", "Ethernet"; "4 ms"; "408 Mbps".
        public static func shortLink(_ s: Side) -> String? { link(s, short: true) }
        public static func time(_ v: Double) -> String { ms(v) }
        public static func rate(_ mbps: Double) -> String { "\(number(mbps)) Mbps" }
        public static func tenth(_ v: Double) -> Double { ConnectionTest.tenth(v) }

        /// The link's quality in a word after it: "good link" (iOS's word), "weak signal" (the Mac's own reading).
        private static func strength(_ s: Side, _ p: Part, _ r: Report) -> String? {
            if s.link == Link.wifi.rawValue, let signal = s.signal {
                return signal >= -67 ? String(localized: "good signal") : signal >= -75 ? String(localized: "fair signal") : String(localized: "weak signal")
            }
            // A lesser word only where it costs something; All Figures has it always.
            if s.quality != "good", !linkCosts(p, r) { return nil }
            switch s.quality {
            case "good": return String(localized: "good link")
            case "moderate": return String(localized: "fair link")
            case "minimal": return String(localized: "weak link")
            default: return nil
            }
        }

        private static func router(_ s: Side) -> String? {
            guard let t = s.router else { return s.routerSilent == true ? String(localized: "the router doesn’t answer pings") : nil }
            let slow = judge(router: t) > .good
            guard slow else { return String(localized: "router in \(ms(t.middle))") }
            let worst = Int(t.worst.rounded())
            return t.lost > 0 ? String(localized: "router in \(ms(t.middle)), worst \(worst), \(t.lost) of \(t.sent) lost")
                              : String(localized: "router in \(ms(t.middle)), worst \(worst)")
        }

        // MARK: A part's line

        /// Under a part's name. `skip`'s words where it was not tested.
        public static func line(_ p: Part, _ r: Report, _ v: Viewer) -> String {
            switch p {
            case .device: return machine(r.device, .device, r) ?? String(localized: "Not known")
            case .mac:
                guard let mac = r.mac else { return String(localized: "Update Sill on \(v.macInside.after) to test its side.") }
                return machine(mac, .mac, r) ?? String(localized: "Not known")
            case .between:
                var parts: [String] = []
                if let t = tripsJudged(r) {
                    let slow = findings(.between, r).contains { $0.cause == .trips && $0.verdict > .good }
                    parts.append(slow ? String(localized: "\(ms(t.middle)) round trip, worst \(Int(t.worst.rounded()))") : String(localized: "\(ms(t.middle)) round trip"))
                }
                if let down = r.between.down {
                    let device = v.deviceInside.after
                    if let up = r.between.up {
                        parts.append(v.onDevice ? String(localized: "\(number(down)) Mbps here, \(number(up)) back") : String(localized: "\(number(down)) Mbps to \(device), \(number(up)) back"))
                    } else {
                        parts.append(v.onDevice ? String(localized: "\(number(down)) Mbps here") : String(localized: "\(number(down)) Mbps to \(device)"))
                    }
                }
                if r.device.vpn == true || r.mac?.vpn == true { parts.append(String(localized: "by VPN")) }
                return parts.isEmpty ? String(localized: "No answer came.") : parts.joined(separator: " · ")
            case .picture:
                guard let sent = r.picture.sent, let shown = r.picture.shown else {
                    return pictureSkipped(Skip.read(r.pictureSkip) ?? .other, v)
                }
                var parts = [r.picture.arrivedOnly == true ? String(localized: "\(whole(shown)) of \(whole(sent)) fps arrived") : String(localized: "\(whole(shown)) of \(whole(sent)) fps shown")]
                if let t = r.picture.toScreen { parts.append(v.onDevice ? String(localized: "\(ms(t)) to this screen") : String(localized: "\(ms(t)) to its screen")) }
                if let first = slowStart(r.picture) { parts.append(String(localized: "\(whole(first)) fps in the first second")) }
                return parts.joined(separator: " · ")
            case .internet: return internet(r, v)
            }
        }

        private static func machine(_ s: Side, _ p: Part, _ r: Report) -> String? {
            let first = listed([link(s), strength(s, p, r)])
            var parts = [first.isEmpty ? nil : first, router(s)].compactMap { $0 }
            if s.heat == "serious" || s.heat == "critical" { parts.append(String(localized: "hot", comment: "Of an iPhone, iPad or Mac: “Wi‑Fi 6 · router in 4 ms · hot”")) }
            if s.firewall == "blocks" { parts.append(String(localized: "the firewall keeps devices out")) }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }

        /// 119.6 → "120", never more than what was sent rounds to.
        private static func whole(_ fps: Double) -> Int { Int(fps.rounded()) }

        /// Only what the two systems say: Sill loads nothing to find out.
        private static func internet(_ r: Report, _ v: Viewer) -> String {
            let device = r.macAlone == true ? nil : r.device.online, mac = r.mac?.online
            var out: String
            switch (device, mac) {
            case (true?, true?): out = String(localized: "Both are online, \(v.system) and macOS say.")
            case (false?, false?): out = String(localized: "Neither is online, \(v.system) and macOS say.")
            case (false?, true?): out = String(localized: "\(v.device) isn’t online, \(v.system) says.")
            case (true?, false?): out = String(localized: "\(v.mac) isn’t online, macOS says.")
            case (false?, nil): out = String(localized: "\(v.device) isn’t online, \(v.system) says.")
            case (true?, nil): out = String(localized: "\(v.device) is online, \(v.system) says.")
            case (nil, false?): out = String(localized: "\(v.mac) isn’t online, macOS says.")
            case (nil, true?): out = String(localized: "\(v.mac) is online, macOS says.")
            case (nil, nil): return String(localized: "Not known")
            }
            if r.away { out += gapBetween + String(localized: "The speeds above are the internet’s, both ways.") }
            else if r.macAlone != true { out += gapBetween + String(localized: "At home, Sill doesn’t use it.") }
            return out
        }

        // MARK: What was not tested

        private static func pictureSkipped(_ s: Skip, _ v: Viewer) -> String {
            switch s {
            case .still: return String(localized: "Nothing is streaming.")
            case .short: return String(localized: "It ran too briefly to judge.")
            default: return because(s, v)
            }
        }

        /// One sentence for a reason.
        static func because(_ s: Skip, _ v: Viewer) -> String {
            switch s {
            case .streaming: return String(localized: "The test would interrupt the other device’s picture.")
            case .locked: return String(localized: "\(v.mac) is locked.")
            case .recording: return String(localized: "The stream is being recorded.")
            case .busy: return String(localized: "A file, the camera or the microphone is using the connection.")
            case .still: return String(localized: "Nothing is streaming, so there was no picture to test.")
            case .older: return String(localized: "A newer Sill for Mac tests more here.")
            case .short: return String(localized: "The picture ran too briefly to judge.")
            case .stopped: return String(localized: "The test stopped before it was done.")
            case .other: return String(localized: "\(v.mac) couldn’t test more now.")
            }
        }

        /// What of the test is missing, under the answer; nil for a whole one.
        public static func missing(_ r: Report, _ v: Viewer) -> String? {
            guard r.macAlone != true, let why = Skip.read(r.speedSkip) ?? Skip.read(r.pictureSkip) ?? (r.mac == nil ? .older : nil) else { return nil }
            // Each of the three a sentence of its own for every reason: another language joins none of them as English does.
            let both = r.speedSkip != nil && r.pictureSkip != nil, speed = r.speedSkip != nil, mac = v.macInside.after
            switch why {
            case .older, .still, .short, .stopped: return because(why, v)
            case .streaming:
                return both ? String(localized: "Another device is streaming from \(mac) too, so the speed and the picture weren’t tested.")
                    : speed ? String(localized: "Another device is streaming from \(mac) too, so the speed wasn’t tested.")
                    : String(localized: "Another device is streaming from \(mac) too, so the picture wasn’t tested.")
            case .locked:
                return both ? String(localized: "\(v.mac) is locked, so the speed and the picture weren’t tested.")
                    : speed ? String(localized: "\(v.mac) is locked, so the speed wasn’t tested.")
                    : String(localized: "\(v.mac) is locked, so the picture wasn’t tested.")
            case .recording:
                return both ? String(localized: "The stream is being recorded, so the speed and the picture weren’t tested.")
                    : speed ? String(localized: "The stream is being recorded, so the speed wasn’t tested.")
                    : String(localized: "The stream is being recorded, so the picture wasn’t tested.")
            case .busy:
                return both ? String(localized: "A file, the camera or the microphone is using the connection, so the speed and the picture weren’t tested.")
                    : speed ? String(localized: "A file, the camera or the microphone is using the connection, so the speed wasn’t tested.")
                    : String(localized: "A file, the camera or the microphone is using the connection, so the picture wasn’t tested.")
            case .other:
                return both ? String(localized: "\(v.mac) couldn’t test more now, so the speed and the picture weren’t tested.")
                    : speed ? String(localized: "\(v.mac) couldn’t test more now, so the speed wasn’t tested.")
                    : String(localized: "\(v.mac) couldn’t test more now, so the picture wasn’t tested.")
            }
        }

        // MARK: The answer

        /// "Good", "Good, as Far as Tested", "Poor".
        public static func headline(_ r: Report) -> String {
            guard let o = overall(r) else { return String(localized: "Nothing Tested") }
            guard o.partly else { return word(o.verdict) }
            switch o.verdict {
            case .good: return String(localized: "Good, as Far as Tested")
            case .fair: return String(localized: "Fair, as Far as Tested")
            case .poor: return String(localized: "Poor, as Far as Tested")
            }
        }

        /// Under it: what the link carries, or the weak spot.
        public static func answer(_ r: Report, _ v: Viewer) -> String {
            guard let o = overall(r) else { return missing(r, v) ?? String(localized: "No answer came.") }
            guard let weak = o.weak else {
                if let name = quality(r.picture), let share = need(r), let down = r.between.down, let mbps = r.picture.mbps {
                    var out = share < 0.25 ? String(localized: "Carries \(name) with plenty to spare.") : share < 0.5 ? String(localized: "Carries \(name).")
                        : share <= 1 ? String(localized: "Carries \(name), which uses \(mbps) of the \(number(down)) Mbps that get through.")
                        : String(localized: "Every frame came, though \(name) can use \(mbps) Mbps, and \(number(down)) get through.")
                    if r.away, share <= 1 { out = String(localized: "\(name) needs \(mbps) Mbps, and \(number(down)) get through.") }
                    return missing(r, v).map { out + gapBetween + $0 } ?? out
                }
                return missing(r, v) ?? (r.macAlone == true ? String(localized: "Nothing to change on this Mac.") : String(localized: "Nothing to change."))
            }
            let sentence = weakSpot(weak, r, v)
            return missing(r, v).map { sentence + gapBetween + $0 } ?? sentence
        }

        /// A link that carries too little for the Quality: never only that what it needs is less than what gets through.
        private static func tooLittle(_ r: Report) -> String? {
            guard let name = quality(r.picture), let mbps = r.picture.mbps, let down = r.between.down, let share = need(r) else { return nil }
            if share > 1 { return String(localized: "\(name) needs \(mbps) Mbps, and \(number(down)) get through.") }
            return limit(r) == .way ? String(localized: "\(name) needs \(mbps) Mbps of the \(number(down)) that get through, and frames are lost on the way.")
                : String(localized: "\(name) needs \(mbps) Mbps of the \(number(down)) that get through, which leaves little to spare.")
        }

        private static func weakSpot(_ p: Part, _ r: Report, _ v: Viewer) -> String {
            let c = cause(p, r)
            switch p {
            case .device, .mac:
                let name = p == .mac ? v.mac : v.device, s = (p == .mac ? r.mac : r.device) ?? Side()
                switch c {
                case .heat?: return String(localized: "\(name) is hot, which slows it down.")
                case .firewall?: return String(localized: "\(name)’s firewall keeps devices out.")
                default:
                    let what: String
                    switch s.link.flatMap(Link.init(rawValue:)) {
                    case .wifi?: what = String(localized: "Wi\u{2011}Fi")
                    case .cellular?: what = String(localized: "cellular connection")
                    case .ethernet?: what = String(localized: "way to the router")
                    default: what = String(localized: "link", comment: "How a device or a Mac is connected, of no known kind: “This iPad’s link is the weak spot.”")
                    }
                    return String(localized: "\(name)’s \(what) is the weak spot.")
                }
            case .between:
                if c == .speed, let why = tooLittle(r) { return why }
                guard let t = tripsJudged(r) else { return String(localized: "The way between the two is the weak spot.") }
                // Long only now and then.
                if judge(lost: t) == .good, judge(t.middle, r.away ? 40 : 10, .infinity) == .good { return String(localized: "Round trips jump between \(ms(t.middle)) and \(ms(t.worst)), so motion may stutter.") }
                return judge(lost: t) > .good && judge(t.middle, 40, 90) == .good
                    ? String(localized: "\(t.lost) of \(t.sent) round trips never came back.")
                    : String(localized: "A round trip takes \(ms(t.middle)), so what you do shows late.")
            case .picture:
                guard let sent = r.picture.sent, let shown = r.picture.shown else { return String(localized: "The picture is the weak spot.") }
                let arrive = String(localized: "arrive", comment: "Of a picture’s frames, in “Only 80 of 120 frames a second arrive.”")
                return String(localized: "Only \(whole(shown)) of \(whole(sent)) frames a second \(r.picture.arrivedOnly == true ? arrive : String(localized: "reach the screen")).")
            case .internet:
                return r.device.online == false ? String(localized: "\(v.device) isn’t online.") : String(localized: "\(v.mac) isn’t online.")
            }
        }

        // MARK: What to do

        /// At most three things a person can do, the one that helps most first; none for a good result, and none without a
        /// measured cost behind it (`side`, `wayCosts`, `limit`; docs/connection-test-plan.md, "What each line of advice needs").
        public static func advice(_ r: Report, _ v: Viewer) -> [String] {
            var out: [String] = []
            func add(_ s: String) { if !out.contains(s) { out.append(s) } }
            let mac = verdict(.mac, r) ?? .good, device = verdict(.device, r) ?? .good
            let picture = verdict(.picture, r) ?? .good
            let limit = limit(r), cable = r.device.link == Link.cable.rawValue, leaves = radioLeavesCosts(r)
            if leaves { add(radioLeaves(v.mac)) }
            if let s = r.mac, mac > .good {
                switch cause(.mac, r) {
                case .firewall?: add(String(localized: "Let Sill through the firewall in System Settings on \(v.macInside.after), under Network."))
                case .heat?: add(String(localized: "Let \(v.macInside.object) cool down."))
                // Said already, and moving closer changes nothing of it.
                case .router? where leaves: break
                default:
                    add(s.link == Link.wifi.rawValue ? String(localized: "Plug \(v.macInside.object) into the router with a cable, or move it closer.")
                                                     : String(localized: "Check \(v.macInside.after)’s network cable, and restart the router."))
                }
            }
            if directWirelessCosts(r) {
                add(String(localized: "Turn off Direct Wireless Connection. It takes \(v.macInside.object) off its Wi\u{2011}Fi for moments."))
            }
            if device > .good {
                switch cause(.device, r) {
                case .heat?: add(String(localized: "Let \(v.deviceInside.object) cool down."))
                case .firewall?: break
                default:
                    switch r.device.link {
                    case Link.cellular.rawValue: add(String(localized: "Move to where \(v.deviceInside.subject) has a better signal."))
                    case Link.ethernet.rawValue: add(String(localized: "Check \(v.deviceInside.after)’s network cable, and restart the router."))
                    default: add(String(localized: "Move \(v.deviceInside.object) closer to the router."))
                    }
                }
            }
            // The link carries too little for the Quality, and it cost frames, or no picture was measured (`speedJudged`).
            let share = need(r) ?? 0
            if (speedJudged(r) ?? .good) > .good, let why = tooLittle(r) {
                if let fits = fits(r) {
                    add(out.isEmpty ? String(localized: "Choose \(fits.name): \(why)", comment: "What to do, and why. The first name is a Quality (“Balanced”), the second a whole sentence: “Pro at 120 fps needs 80 Mbps, and 61 get through.”")
                                    : String(localized: "Until then, choose \(fits.name): \(why)", comment: "After another thing to do. The first name is a Quality (“Balanced”), the second a whole sentence: “Pro at 120 fps needs 80 Mbps, and 61 get through.”"))
                } else if (r.picture.fps ?? 0) > 60 {
                    add(chooseRate(rateThatFits(r, of: v.frameRates), why))
                } else {
                    add(cable ? String(localized: "Try another USB cable: \(why)", comment: "What to do, and why, a whole sentence: “Low at 60 fps needs 4 Mbps, and 3 get through.”")
                              : String(localized: "Use the USB cable, or a faster network: \(why)", comment: "What to do, and why, a whole sentence: “Low at 60 fps needs 4 Mbps, and 3 get through.”"))
                }
            } else if let t = tripsJudged(r), judge(trips: t, away: r.away) > .good, mac == .good, device == .good, !leaves {
                add(r.away ? String(localized: "Away from home the way is long. The Low and Efficient qualities keep it as short as it gets.")
                    : cable ? String(localized: "Unplug the USB cable and plug it in again.")
                    : r.device.link == Link.direct.rawValue ? String(localized: "Move \(v.deviceInside.object) closer to \(v.macInside.after).")
                    : String(localized: "Restart the router. If that doesn’t help, use the USB cable."))
            }
            if picture > .good, let limit, let sent = r.picture.sent, let encoded = r.picture.encoded, let arrived = r.picture.arrived, let shown = r.picture.shown {
                let fast = (r.picture.fps ?? 0) > 60
                switch limit {
                case .mac:
                    let mac = v.macInside.subject, made = whole(encoded), of = whole(sent)
                    if let e = r.picture.encodeMs, let fps = r.picture.fps, e > 1000 / Double(max(fps, 1)) {
                        let why = String(localized: "\(mac) keeps up with \(made) of \(of) frames a second.", comment: "Why, after what to do: “Choose 60 fps: this Mac keeps up with …”")
                        let sharp = r.picture.standard != true, unhurried = r.picture.prioritized != true
                        // A rate this Mac was measured to hold first, and then no switch that costs something of the picture.
                        if let holds = rateTheEncoderHolds(r, of: v.frameRates) {
                            add(sharp ? String(localized: "Choose \(holds) fps, or Standard resolution: \(why)", comment: "What to do, and why, a whole sentence: “this Mac keeps up with 60 of 120 frames a second.”") : chooseRate(holds, why))
                        } else if sharp {
                            add(unhurried ? String(localized: "Choose Standard resolution, or turn on Prioritize Encoding Speed: \(why)", comment: "What to do, and why, a whole sentence: “this Mac keeps up with 60 of 120 frames a second.”")
                                          : String(localized: "Choose Standard resolution: \(why)", comment: "What to do, and why, a whole sentence: “this Mac keeps up with 60 of 120 frames a second.”"))
                        } else if unhurried {
                            add(String(localized: "Turn on Prioritize Encoding Speed: \(why)", comment: "What to do, and why, a whole sentence: “this Mac keeps up with 60 of 120 frames a second.”"))
                        } else if fast {
                            add(chooseRate(60, why))
                        }
                    } else {
                        // Its frames are quick, so no setting of the picture is to blame.
                        add(String(localized: "Test again when \(mac) is less busy: it keeps up with \(made) of \(of) frames a second."))
                    }
                    if r.mac?.lowPower == true { add(String(localized: "Turn off Low Power Mode on \(v.macInside.after).")) }
                case .way:
                    if share < 0.5, let bitrate = r.picture.bitrate, QualityPreset.allCases.contains(where: { $0.rawValue < bitrate }) {
                        add(String(localized: "Choose a lower Quality: \(whole(arrived)) of \(whole(encoded)) frames a second arrive."))
                    }
                case .device:
                    if r.device.lowPower == true { add(String(localized: "Turn off Low Power Mode on \(v.deviceInside.after).")) }
                    else if fast { add(String(localized: "Choose 60 fps: \(v.deviceInside.subject) shows \(whole(shown)) of the \(whole(arrived)) frames a second that arrive.")) }
                }
            }
            if verdict(.internet, r) == .poor, r.away || r.macAlone == true {
                add(String(localized: "Restart the router, and look at the internet connection of \(r.device.online == false ? v.deviceInside.after : v.macInside.after)."))
            }
            return Array(out.prefix(3))
        }

        /// The Mac's radio is asked onto other channels by macOS itself (RadioAir): what happens, and what helps. In a Connection Test's
        /// What to Do and in Sill for Mac's Settings, only while the Mac reads it of itself. `mac`: its name, or "This Mac".
        public static func radioLeaves(_ mac: String) -> String {
            String(localized: "\(mac)’s Wi\u{2011}Fi keeps leaving your network for a moment to look for Apple devices nearby, like AirDrop does, so the picture can stutter. Plug the Mac into Ethernet or use the USB cable, and it won’t matter.",
                   comment: "Shown only while it is so. The name is the Mac’s, or “This Mac”.")
        }

        private static func chooseRate(_ fps: Int, _ why: String) -> String {
            String(localized: "Choose \(fps) fps: \(why)", comment: "What to do, and why, a whole sentence: “Low at 120 fps needs 8 Mbps, and 7 get through.”")
        }

        // MARK: The way, drawn

        /// What is drawn between the two: one leg (a cable, straight to the Mac, or no router known), or two with the router or
        /// the internet in the middle; each with its words and how good it is (nil: not judged).
        public struct Way: Equatable, Sendable {
            public enum Middle: Equatable, Sendable { case router, internet }
            public struct Leg: Equatable, Sendable {
                public var words: String
                public var verdict: Verdict?
                public init(words: String, verdict: Verdict?) { self.words = words; self.verdict = verdict }
            }
            public var middle: Middle?
            public var legs: [Leg]
            public init(middle: Middle?, legs: [Leg]) { self.middle = middle; self.legs = legs }
        }

        /// Nil where there is nothing to draw: the Mac alone, or one whose side is not known.
        public static func way(_ r: Report) -> Way? {
            guard r.macAlone != true, let mac = r.mac else { return nil }
            let trip = r.between.trips.map { ms($0.middle) }
            let cable = r.device.link == Link.cable.rawValue || mac.link == Link.cable.rawValue
            if cable || r.device.link == Link.direct.rawValue || mac.link == Link.direct.rawValue {
                return Way(middle: nil, legs: [.init(words: listed([cable ? String(localized: "USB cable") : String(localized: "Direct Wireless"), trip]),
                                                     verdict: verdict(.between, r))])
            }
            func leg(_ s: Side, _ p: Part) -> Way.Leg {
                .init(words: !r.away ? s.router.map { ms($0.middle) } ?? link(s) ?? "–" : shortLink(s) ?? "–", verdict: verdict(p, r))
            }
            return Way(middle: r.away ? .internet : .router, legs: [leg(r.device, .device), leg(mac, .mac)])
        }

        // MARK: Every figure

        public struct Section: Equatable, Sendable {
            public var part: Part
            public var title: String
            public var verdict: Verdict?
            public var rows: [Row]
        }
        public struct Row: Equatable, Sendable {
            public var name: String, value: String
            public init(_ name: String, _ value: String) { self.name = name; self.value = value }
        }

        private static func trips(_ t: Trips, jitter: Bool) -> String {
            "\(t.middle) ms, worst \(t.worst)" + (jitter ? ", jitter \(t.jitter)" : "") + (jitter && t.lost == 0 ? "" : ", \(t.lost) of \(t.sent) lost")
        }

        /// The parts with every figure known of each, a row left out where there is none.
        public static func figures(_ r: Report, _ v: Viewer) -> [Section] {
            func machine(_ s: Side, mac: Bool) -> [Row] {
                var rows: [Row] = []
                func add(_ name: String, _ value: String?) { if let value { rows.append(Row(name, value)) } }
                let g = s.wifi.map { "Wi\u{2011}Fi \($0)" }
                add("Link", s.link == Link.wifi.rawValue ? [g ?? "Wi\u{2011}Fi", s.band.map { "\($0) GHz" }].compactMap { $0 }.joined(separator: ", ") : link(s))
                if s.link == Link.wifi.rawValue {
                    add("Channel", s.channel.map { "\($0)" + (s.width.map { ", \($0) MHz wide" } ?? "") })
                    add("Wi\u{2011}Fi’s rate", s.rate.map { "\($0) Mb/s" })
                    add("Signal", s.signal.map { "\($0) dBm" + (s.noise.map { ", noise \($0)" } ?? "") })
                } else if let on = s.wifiOn { add("Wi\u{2011}Fi", on ? "On, not used for this" : "Off") }
                add("Link quality, by \(mac ? "macOS" : v.system)", ["good": "Good", "moderate": "Moderate", "minimal": "Minimal"][s.quality ?? ""])
                add("Router", s.router.map { trips($0, jitter: false) } ?? (s.routerSilent == true ? "Doesn’t answer pings" : nil))
                add("Direct Wireless", s.directWireless.map { $0 ? "On" : "Off" })
                add("Firewall", ["off": "Off", "allows": "On, lets Sill in", "blocks": "On, keeps devices out"][s.firewall ?? ""])
                add("Low Power Mode", s.lowPower.map { $0 ? "On" : "Off" })
                add("Heat", ["normal": "Normal", "fair": "Warm", "serious": "Hot", "critical": "Very hot"][s.heat ?? ""])
                add("Low Data Mode", s.lowData.map { $0 ? "On" : "Off" })
                add("VPN", s.vpn.map { $0 ? "Used for this" : "Not used for this" })
                add("System", s.system.map { "\(mac ? "macOS" : v.system) \($0)" })
                add("Sill", s.app)
                add("Model", s.model)
                return rows
            }
            var out: [Section] = []
            func section(_ p: Part, _ rows: [Row]) {
                if !rows.isEmpty { out.append(Section(part: p, title: part(p, v), verdict: verdict(p, r), rows: rows)) }
            }
            if r.macAlone != true { section(.device, machine(r.device, mac: false)) }
            if let mac = r.mac { section(.mac, machine(mac, mac: true)) }
            var rows: [Row] = []
            func add(_ name: String, _ value: String?) { if let value { rows.append(Row(name, value)) } }
            add("Round trip", r.between.trips.map { trips($0, jitter: true) })
            add("While streaming", r.between.busy.map { trips($0, jitter: true) })
            add("To \(v.deviceInside.after)", r.between.down.map { "\(number($0)) Mbps" })
            add("To \(v.macInside.after)", r.between.up.map { "\(number($0)) Mbps" })
            add("Sent again", r.between.resent.map { "\(tenth($0))%" })
            if let name = quality(r.picture) { add("\(name) needs", r.picture.mbps.map { "\($0) Mbps" }) }
            if r.speedSkip != nil { add("Speed", skipped) }
            section(.between, rows)
            rows = []
            let p = r.picture
            if let w = p.width, let h = p.height {
                add("Sent", "\(w)×\(h)" + (p.fps.map { ", \($0) fps" } ?? "") + (p.mbps.map { ", \($0) Mbps" } ?? ""))
            }
            add("Encoder", p.encodeMs.map { "\($0) ms a frame" + (p.encodeMaxMs.map { ", worst \($0)" } ?? "") + (p.software == true ? ", software" : "") })
            if let sent = p.sent, let encoded = p.encoded { add("Encoded", "\(tenth(encoded)) of \(tenth(sent)) fps") }
            if let sent = p.sent, let shown = p.shown { add(p.arrivedOnly == true ? "Arrived" : "Shown", "\(tenth(shown)) of \(tenth(sent)) fps" + (p.slowest.map { $0 < 0.9 * shown ? ", slowest second \(tenth($0))" : "" } ?? "")) }
            add("Mac to screen", p.toScreen.map { "\($0) ms" + (p.give.map { ", give or take \($0)" } ?? "") })
            add("First second", slowStart(p).map { "\(tenth($0)) fps" + (p.firstMs.map { ", \($0) ms a frame" } ?? "") })
            add("Even Motion’s lead", p.lead.map { "\($0) ms" })
            if r.pictureSkip != nil { add("Picture", skipped) }
            section(.picture, rows)
            rows = []
            if r.macAlone != true { add(v.device, r.device.online.map { $0 ? "Online, by \(v.system)" : "Not online, by \(v.system)" }) }
            add(v.mac, r.mac?.online.map { $0 ? "Online, by macOS" : "Not online, by macOS" })
            section(.internet, rows)
            return out
        }

        // MARK: Copy Results

        /// Every figure as text, for a bug report: no name of a person, a machine or a network, and no address. `when` is the
        /// test's time as the caller writes it, `frameRates` the viewer's.
        public static func copyText(_ r: Report, when: String, frameRates: [Int] = SettingsChoices.maxFPSBefore080) -> String {
            let clean = r.cleaned()
            let v = Viewer.nobody(Viewer.kind(ofModel: clean.device.model), frameRates: frameRates)
            var lines = ["Sill Connection Test", when, "Overall: \(headline(clean)). \(answer(clean, v))"]
            for s in figures(clean, v) {
                lines += ["", "\(s.title): \(word(s.verdict, of: s.part))"] + s.rows.map { "\($0.name): \($0.value)" }
            }
            let todo = advice(clean, v)
            if !todo.isEmpty { lines += ["", "What to do:"] + todo }
            return lines.joined(separator: "\n") + "\n"
        }
    }
}

/// Between two sentences joined into one line: a space in English, none in Chinese and Japanese. By this name as in
/// SyncNotices.swift, and for the same reason.
private var gapBetween: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
