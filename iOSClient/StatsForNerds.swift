import Foundation
import CoreGraphics

/// Stats for Nerds (docs/stats-plan.md; Noah, 2026-12-20: "a stats for nerds toggle that adds everything you'd expect",
/// and 2026-12-21: "Both sizes, add the copy button."): the switch, the figures as a person reads them, the text the Copy
/// button puts on the pasteboard, where the overlay may sit, and when the device asks the Mac for its own figures.
///
/// Pure: Foundation and CoreGraphics only, so Tests/checks/stats-for-nerds compiles it with FramePace and FrameCushion alone. The overlay
/// (StatsOverlay.swift) draws what this says and measures nothing of its own.
enum StatsForNerds {
    // MARK: The switch and the size

    /// This device's switch, in This iPhone (This iPad) of the Settings panel: off unless turned on (DEFAULT, told to Noah
    /// on 2026-12-20), kept per device, never sent.
    static let key = "statsForNerds"
    static let defaultOn = false
    /// The size last used: the strip (`compact`) or the panel (`full`); the strip the first time.
    static let sizeKey = "statsForNerdsSize"

    enum Size: String, Equatable { case compact, full }

    /// What is stored, read: anything but "full" is the strip, so a stray value never leaves it with no size.
    static func size(_ raw: String?) -> Size { raw == Size.full.rawValue ? .full : .compact }

    /// Whether the overlay is drawn now: its switch on, and the Apps list closed. The list opens over the picture on a
    /// device's side, and upright with Larger Picture, under the overlay, which hid its search box and its apps and took
    /// their taps. Settings, the tour and the pairing overlay cover it themselves.
    static func draws(switchOn: Bool, appsListOpen: Bool) -> Bool { switchOn && !appsListOpen }

    /// Who needs something on that is one for the whole app (the device's battery monitoring; an overlay a window): on with
    /// the first, off with the last.
    struct Holders: Equatable {
        private(set) var count = 0
        init() {}
        /// True for the first: turn it on.
        mutating func hold() -> Bool { count += 1; return count == 1 }
        /// True for the last: put it back.
        mutating func release() -> Bool {
            guard count > 0 else { return false }
            count -= 1
            return count == 0
        }
    }

    // MARK: The Mac's figures (kind 58)

    enum Send: Equatable { case subscribe, stop, none }

    /// Whether to send the Mac a kind 58, and what this connection has asked once it is sent: a subscription while the
    /// switch is on and the Mac's window list says it sends its figures (`hostSends`), a stop when the switch goes off
    /// after one, nothing otherwise. A Mac that stops saying it (another Mac's list, a session's end) is forgotten
    /// without a stop: it would not read one.
    static func ask(hostSends: Bool, switchOn: Bool, asked: Bool) -> (asked: Bool, send: Send) {
        let wanted = hostSends && switchOn
        guard wanted != asked else { return (asked, .none) }
        if wanted { return (true, .subscribe) }
        return (false, hostSends ? .stop : .none)
    }

    // MARK: The figures

    /// The typical and the worst of one second, in whole milliseconds.
    struct Spread: Equatable {
        var typical: Int
        var worst: Int
    }

    /// What the overlay shows, as the device knows it each second: its own measurements, the Mac's window list and kind
    /// 16, and kind 58 where the Mac sent it. Nil is "not known": its row, or its part of a row, is left out, never
    /// shown as 0 or "unknown".
    struct Figures: Equatable {
        // Picture
        /// Frames a second that arrived, and that the display layer showed (nil where iOS does not say).
        var arriving = 0
        var shown: Int?
        /// The stream's picture in pixels, and the codec its format says ("HEVC").
        var pixelWidth: Int?
        var pixelHeight: Int?
        var codec: String?
        /// While HDR shows: how bright this screen goes, now and at most (HDRWords.room).
        var room: String?
        /// The Mac's capture scale (kind 16's Resolution: 1 is every pixel of a Retina screen).
        var scale: Double?
        /// The frames a second the Mac streams at (kind 16's running stream), why it is fewer than this screen shows where
        /// the device can tell (FramePace.reason), and its bitrate target in Mbps.
        var macRate: Int?
        var rateReason: FramePace.Reason?
        /// The refresh rate of the Mac's display that streams, as the Mac says it this second (MacStats.displayHz).
        var macDisplay: Int?
        var targetMbps: Int?
        /// The screen's refreshes a second while the picture moved, as its clock ticked them (FrameClock); from a frame's
        /// arriving to its being on the screen, and to its being decoded (with Picture Smoothing, whose renderer knows).
        var screenRate: Int?
        /// The screen was asked for more than the stream takes: a touch, or something of Sill's that moved (FramePace.Second.raised).
        var screenRaised = false
        /// The rate Sill asked the screen for (FramePace.Follow); nil: it asked for nothing.
        var screenAsked: Int?
        var toShown: FramePace.Spread?
        /// Where iOS's own layer shows the picture: the average alone (FramePace.Second.toShownMean).
        var toShownMean: Double?
        var decode: FramePace.Spread?
        /// How evenly the frames filled the screen's refreshes this second (FramePace.Even).
        var even: FramePace.Even?
        /// Even Motion's lead in milliseconds, while it gives the frames their refreshes (FramePace.Lead).
        var lead: Double?
        /// Megabits a second of picture that arrived in the last second.
        var mbps: Double = 0
        /// From the Mac's encoder to here, over the last second's frames.
        var frameAge: Spread?
        /// Over the last minute: frames that never reached the screen, frames a newer one overtook before the screen's
        /// next refresh, frames thrown away while the picture waited for a keyframe, and keyframes that came; keyframes
        /// this device asked for this session.
        var droppedMinute: Int?
        var overtakenMinute: Int?
        /// Refreshes of the last minute that showed the frame before again.
        var repeatedMinute: Int?
        var waitedMinute = 0
        var keyframesMinute = 0
        var keyframeAsks = 0
        /// Frames a second arriving over the last minute, oldest first (the graph), at most 60.
        var history: [Int] = []

        // Network
        /// The route in the app's words: "Wi‑Fi", "Wired", "Direct", or "Remote" with how ("through Tailscale").
        var route: String?
        var remoteHow: String?
        /// The connection's key exchange in words ("Key exchange X25519MLKEM768 · quantum-safe": KeyExchange.statsLine); nil
        /// where its hellos were not read.
        var keyExchange: String?
        /// The mark before that row.
        var keyMark: KeyMark?
        /// Which of the Mac's own links this session came in on, as the Mac says (`HostSettingsState.cameInOn`).
        var macSide: MacSide?
        var roundTrip: Spread?
        /// How much the round trip varied over the last second: the average change between one and the next.
        var jitter: Int?
        /// Everything that arrived from the Mac this session, in bytes.
        var received: Int64 = 0

        // Mac
        /// Its name as the app shows it: shown in the panel, never copied.
        var macName: String?
        var macModel: String?
        var macOS: String?
        var macSill: String?
        /// What streams: a window of an app, the Desktop (which stop), or the Virtual Desktop with its size and rate.
        var streaming: Streaming?
        var encoder: String?
        var encodeMs: Double?
        var encodeMaxMs: Double?
        /// From a frame's capture until it left the encoder, the wait for the encoder included: the Mac's part of the way.
        var macAgeMs: Double?
        var macAgeMaxMs: Double?
        var captured: Int?
        var encoded: Int?
        var skipped: Int?
        /// Of those encoded, the frames sent to this device, and those kept back while the link had not taken the ones
        /// before them.
        var sent: Int?
        var linkDropped: Int?
        /// The Mac's end of the link (MacStats.link's words) and its speed in Mb/s, where the Mac can read them; and what the
        /// Quality asks in Mbps while a cable's speed holds the target under it.
        var link: String?
        var linkMbps: Int?
        var askedMbps: Int?
        /// The Mac's battery, only from a Mac that has one (the window list's `macBattery`, where the build has it).
        var macBattery: Int?
        var macCharging = false
        /// The Mac's list does not say it sends its figures: an older Sill for Mac.
        var olderMac = false

        // This device
        /// "iPhone", "iPad" (the idiom's word, for the section's title).
        var deviceKind = "iPhone"
        /// The model as the app knows it: "iPhone (iPhone18,3)". No name.
        var deviceModel: String?
        var system: String?
        var appVersion: String?
        var appBuild: String?
        var thermal: Thermal?
        var lowPower: Bool?
        var battery: Int?

        // Sound, while the Mac's sound plays this session
        var soundCodec: String?
        var soundRate: Int?
        var soundChannels: Int?
        var soundBehind: Int?
        var soundLate: Int?

        /// This device's microphone, while it is shared and the Mac hears it (`hears`).
        var microphone: Microphone?
    }

    /// What this device's microphone sends: the recording's format as this device told the Mac, and its packets.
    struct Microphone: Equatable {
        var codec: String?
        var rate: Int?
        var channels: Int?
        /// Bits a second.
        var bitrate: Int?
        /// Packets a second over the last few seconds (MicrophoneLevel.rate).
        var packets: Int?
        /// Packets left out over the last minute because the connection was behind or away.
        var dropped = 0
    }

    /// Whether the microphone shows: shared with this Mac, recording, and the Mac says an app there uses it from this device.
    static func hears(shared: Bool, recording: Bool, macUses: Bool) -> Bool { shared && recording && macUses }

    enum Streaming: Equatable {
        case nothing
        case window(app: String)
        case desktop(stop: Int?)
        case virtualDesktop(width: Int?, height: Int?, scale: Int?, hz: Int?)
    }

    enum Thermal: String, Equatable { case nominal, fair, serious, critical }

    /// The Mac's end of a session at home, where it can be another link than this device's: its Ethernet or its Wi-Fi. Over
    /// the USB cable and Direct both ends are the route's own word.
    enum MacSide: Equatable {
        case ethernet, wifi

        /// From kind 16's word (HostSettingsState.CameIn, spelled here so that this file compiles on its own): nil from a
        /// Mac before 0.7.1, and for a word this app does not know.
        init?(cameInOn: String?) {
            switch cameInOn {
            case "ethernet"?: self = .ethernet
            case "wifi"?: self = .wifi
            default: return nil
            }
        }

        var words: String { self == .ethernet ? "to the Mac’s Ethernet" : "to the Mac’s Wi\u{2011}Fi" }
    }

    // MARK: The words

    enum Copy {
        static let title = String(localized: "Stats for Nerds")
        /// After "Mac at 60": why it is no more.
        static func reason(_ r: FramePace.Reason, device: String) -> String {
            switch r {
            case .setting: return String(localized: "its Frame Rate setting")
            case .lowPower: return String(localized: "this \(device)’s Low Power Mode")
            case .away: return String(localized: "away from home")
            case .softwareEncoder: return String(localized: "its software encoder")
            case .display: return String(localized: "its display")
            }
        }
        static func footnote(device: String) -> String {
            String(localized: "Shows the stream’s figures over the picture: frames a second, round trip, megabits a second and the route. Tap them for everything this \(device) and the Mac know; Copy puts them on the clipboard, without names or addresses.")
        }
        static let copy = String(localized: "Copy")
        static let copied = String(localized: "Copied")
        static let olderMac = String(localized: "A newer Sill for Mac shows more here.")
        static let graphLabel = String(localized: "Frames a second, the last minute")
        /// Under the Mac's frames a second: why they are no more.
        static func limit(_ l: MacLimit) -> String {
            switch l {
            case .encoder(let skipped, let captured): return String(localized: "The encoder can’t keep up: \(skipped) of \(captured) skipped")
            case .picture(let changes): return String(localized: "Only changes are sent: \(changes) in the last second")
            }
        }
    }

    /// A row: what it says, what VoiceOver says, and whether it names a person or a place (left out of the copy).
    struct Row: Equatable {
        var text: String
        var spoken: String
        var named = false
        /// Drawn before the words, never copied nor spoken: it says no more than they do.
        var mark: KeyMark? = nil
    }

    /// What the key exchange's row has in front (ConnectionDetails.Mark, which the overlay draws).
    enum KeyMark: Equatable { case lock, safe, both }

    struct Section: Equatable {
        var title: String
        var rows: [Row]
        /// The Picture section draws the frames-a-second graph after its second row.
        var graphAfter: Int?
        /// The Microphone section draws its level after its first row.
        var levelAfter: Int? = nil
    }

    /// "116 fps · 7 ms · 18.4 Mbps · Wi‑Fi": the strip.
    static func compact(_ f: Figures) -> String {
        var parts = ["\(f.arriving) fps", f.roundTrip.map { "\($0.typical) ms" } ?? "– ms", "\(mbps(f.mbps)) Mbps"]
        if let route = f.route { parts.append(route) }
        return parts.joined(separator: " · ")
    }

    static func compactSpoken(_ f: Figures) -> String {
        var parts = ["\(f.arriving) frames a second", f.roundTrip.map { "\($0.typical) millisecond round trip" } ?? "no round trip yet",
                     "\(mbps(f.mbps)) megabits a second"]
        if let route = f.route { parts.append(route == "Wi\u{2011}Fi" ? "Wi-Fi" : route) }
        if f.microphone != nil { parts.append("the Mac hears the microphone") }
        return parts.joined(separator: ", ")
    }

    /// The panel's sections, in order: Picture, Network, Mac, This ‹device›, Sound while it plays, and Microphone while the
    /// Mac hears it.
    static func sections(_ f: Figures) -> [Section] {
        var out: [Section] = []

        // Picture
        var picture: [Row] = []
        var first: [String] = []
        if let w = f.pixelWidth, let h = f.pixelHeight { first.append("\(w)×\(h)") }
        if let c = f.codec { first.append(c) }
        if let s = f.scale { first.append("scale \(number(s))×") }
        if !first.isEmpty { picture.append(Row(text: first.joined(separator: " · "), spoken: first.joined(separator: ", ").replacingOccurrences(of: "×", with: " by "))) }
        if let room = f.room { picture.append(Row(text: room, spoken: room.replacingOccurrences(of: "×", with: " times"))) }
        var rate = "\(f.arriving) fps arriving"
        var rateSpoken = "\(f.arriving) frames a second arriving"
        if let shown = f.shown { rate += " · \(shown) shown"; rateSpoken += ", \(shown) shown" }
        if let mac = f.macRate {
            let why = f.rateReason.map { Copy.reason($0, device: f.deviceKind) }
            rate += " · Mac at \(mac)" + (why.map { " (\($0))" } ?? "") + (f.macDisplay.map { ", its display at \($0) Hz" } ?? "")
            rateSpoken += ", the Mac streams at \(mac)" + (why.map { ": \($0)" } ?? "") + (f.macDisplay.map { ", its display at \($0) hertz" } ?? "")
        }
        picture.append(Row(text: rate, spoken: rateSpoken))
        var screen: [String] = []
        var screenSpoken: [String] = []
        if let hz = f.screenRate {
            let asked = f.screenAsked.map { " (asked for \($0)" + (f.screenRaised ? ", for a touch or Sill’s own movement)" : ")") } ?? ""
            // Whose screen: "Screen 120 Hz" beside "Mac at 90" was read as the Mac's (Noah, 2026-12-27).
            screen.append("This \(f.deviceKind)’s screen at \(hz) Hz\(asked)")
            screenSpoken.append("This \(f.deviceKind)’s screen at \(hz) hertz\(asked)")
        }
        if let mean = f.toShownMean {      // iOS's layer says no worst
            screen.append("arriving to shown \(number(mean)) ms on average")
            screenSpoken.append("arriving to shown \(number(mean)) milliseconds on average")
        }
        if let t = f.toShown {
            screen.append("arriving to shown \(number(t.typical)) ms, worst \(number(t.worst))")
            screenSpoken.append("arriving to shown \(number(t.typical)) milliseconds, worst \(number(t.worst))")
        }
        if let d = f.decode {
            screen.append("decoding \(number(d.typical)) ms")
            screenSpoken.append("decoding \(number(d.typical)) milliseconds")
        }
        if let s = screen.first {
            screen[0] = s.prefix(1).uppercased() + s.dropFirst()
            picture.append(Row(text: screen.joined(separator: " · "), spoken: screenSpoken.joined(separator: ", ")))
        }
        // Only of a second in which the picture ran at the stream's rate: else there is no rhythm to miss.
        if let e = f.even, let longest = e.longest {
            let macs = e.macs > 0 ? " (\(e.macs) the Mac skipped)" : ""
            var text: [String] = ["\(e.repeats) repeated\(macs)", "longest \(number(longest)) ms"]
            var spoken: [String] = ["\(e.repeats) refreshes repeated\(macs)", "longest \(number(longest)) milliseconds"]
            if e.held > 0 {
                text.append("\(e.held) held")
                spoken.append("\(e.held) held")
            }
            if let lead = f.lead {
                text.append("\(EvenMotion.title) \(number(lead)) ms")
                spoken.append("\(EvenMotion.title) \(number(lead)) milliseconds")
            }
            picture.append(Row(text: text.joined(separator: " · "), spoken: spoken.joined(separator: ", ")))
        }
        var data = "\(mbps(f.mbps)) Mbps"
        var dataSpoken = "\(mbps(f.mbps)) megabits a second"
        if let t = f.targetMbps { data += " · " + targetText(t, asked: f.askedMbps); dataSpoken += ", " + targetText(t, asked: f.askedMbps) }
        if let age = f.frameAge {
            data += " · age \(age.typical) ms, worst \(age.worst)"
            dataSpoken += ", frame age \(age.typical) milliseconds, worst \(age.worst)"
        }
        picture.append(Row(text: data, spoken: dataSpoken))
        var minute: [String] = []
        if let d = f.droppedMinute { minute.append("\(d) dropped") }
        if let o = f.overtakenMinute { minute.append("\(o) overtaken") }
        if let r = f.repeatedMinute { minute.append("\(r) repeated") }
        minute.append("\(f.waitedMinute) waited for a keyframe")
        minute.append("\(f.keyframesMinute) keyframes")
        picture.append(Row(text: "Last minute: " + minute.joined(separator: " · "), spoken: "In the last minute, " + minute.joined(separator: ", ")))
        picture.append(Row(text: "Keyframes asked for: \(f.keyframeAsks)", spoken: "Keyframes asked for this session: \(f.keyframeAsks)"))
        out.append(Section(title: "Picture", rows: picture, graphAfter: f.history.count >= 2 ? 2 : nil))

        // Network
        var network: [Row] = []
        if let route = f.route {
            // The Mac's own word on its end with its speed (`link`); from a Mac that says only how the session came in
            // (`cameInOn`), that.
            let told = routeText(route, link: f.link, mbps: f.linkMbps)
            let text = f.remoteHow.map { "\(route), \($0)" } ?? (told != route ? told : f.macSide.map { "\(route), \($0.words)" } ?? route)
            let spoken = text.replacingOccurrences(of: "Mb/s", with: "megabits a second").replacingOccurrences(of: "Gb/s", with: "gigabits a second")
            network.append(Row(text: text, spoken: spoken.replacingOccurrences(of: "\u{2011}", with: "-").replacingOccurrences(of: " · ", with: ", ")))
        }
        if let rtt = f.roundTrip {
            var text = "Round trip \(rtt.typical) ms, worst \(rtt.worst)"
            var spoken = "Round trip \(rtt.typical) milliseconds, worst \(rtt.worst)"
            if let j = f.jitter { text += " · jitter \(j) ms"; spoken += ", jitter \(j)" }
            network.append(Row(text: text, spoken: spoken))
        }
        if let keys = f.keyExchange { network.append(Row(text: keys, spoken: keys.replacingOccurrences(of: " · ", with: ", "), mark: f.keyMark)) }
        network.append(Row(text: "Received \(megabytes(f.received)) MB", spoken: "Received \(megabytes(f.received)) megabytes this session"))
        out.append(Section(title: "Network", rows: network, graphAfter: nil))

        // Mac
        var mac: [Row] = []
        if let name = f.macName, !name.isEmpty { mac.append(Row(text: name, spoken: name, named: true)) }
        var about: [String] = []
        if let m = f.macModel { about.append(m) }
        if let os = f.macOS { about.append("macOS \(os)") }
        if let v = f.macSill { about.append("Sill \(v)") }
        if !about.isEmpty { mac.append(Row(text: about.joined(separator: " · "), spoken: about.joined(separator: ", "))) }
        if let s = f.streaming, let text = streamingText(s) { mac.append(Row(text: text, spoken: text.replacingOccurrences(of: "×", with: " by ").replacingOccurrences(of: "@", with: " at "))) }
        if f.olderMac {
            mac.append(Row(text: Copy.olderMac, spoken: Copy.olderMac))
        } else {
            var enc: [String] = []
            var encSpoken: [String] = []
            if let e = f.encoder { enc.append("Encoder \(e)"); encSpoken.append("\(e) encoder") }
            if let ms = f.encodeMs {
                enc.append("\(number(ms)) ms a frame" + (f.encodeMaxMs.map { ", worst \(number($0))" } ?? ""))
                encSpoken.append("\(number(ms)) milliseconds a frame" + (f.encodeMaxMs.map { ", worst \(number($0))" } ?? ""))
            }
            if !enc.isEmpty { mac.append(Row(text: enc.joined(separator: " · "), spoken: encSpoken.joined(separator: ", "))) }
            if let ms = f.macAgeMs {
                let worst = f.macAgeMaxMs.map { ", worst \(number($0))" } ?? ""
                mac.append(Row(text: "Captured to encoded \(number(ms)) ms" + worst, spoken: "Captured to encoded, \(number(ms)) milliseconds" + worst))
            }
            var frames: [String] = []
            if let c = f.captured { frames.append("captured \(c)") }
            if let e = f.encoded { frames.append("encoded \(e)") }
            frames += framesAfter(skipped: f.skipped, sent: f.sent, dropped: f.linkDropped)
            if !frames.isEmpty {
                let text = "Frames a second: " + frames.joined(separator: " · ")
                mac.append(Row(text: text, spoken: "Frames a second, " + frames.joined(separator: ", ")))
            }
            if let why = macLimit(captured: f.captured, skipped: f.skipped, rate: f.macRate) {
                mac.append(Row(text: Copy.limit(why), spoken: Copy.limit(why)))
            }
        }
        if let b = f.macBattery {
            let text = "Battery \(b)%" + (f.macCharging ? ", on power" : "")
            mac.append(Row(text: text, spoken: "Battery \(b) percent" + (f.macCharging ? ", on power" : "")))
        }
        out.append(Section(title: "Mac", rows: mac, graphAfter: nil))

        // This device
        var device: [Row] = []
        var who: [String] = []
        if let m = f.deviceModel { who.append(m) }
        if let s = f.system { who.append((f.deviceKind == "iPad" ? "iPadOS" : "iOS") + " \(s)") }
        if let v = appVersionText(f) { who.append(v) }
        if !who.isEmpty { device.append(Row(text: who.joined(separator: " · "), spoken: who.joined(separator: ", "))) }
        var state: [String] = []
        if let t = f.thermal { state.append("thermal \(t.rawValue)") }
        if let low = f.lowPower { state.append("Low Power Mode \(low ? "on" : "off")") }
        if let b = f.battery { state.append("battery \(b)%") }
        if !state.isEmpty {
            let text = state.joined(separator: " · ")
            device.append(Row(text: text.prefix(1).uppercased() + text.dropFirst(), spoken: state.joined(separator: ", ").replacingOccurrences(of: "%", with: " percent")))
        }
        out.append(Section(title: "This \(f.deviceKind)", rows: device, graphAfter: nil))

        // Sound, only while it plays (its format known)
        if f.soundCodec != nil {
            var sound: [Row] = []
            var format: [String] = []
            if let c = f.soundCodec { format.append(c.uppercased()) }
            if let r = f.soundRate { format.append("\(number(Double(r) / 1000)) kHz") }
            if let ch = f.soundChannels { format.append(ch == 1 ? "mono" : ch == 2 ? "stereo" : "\(ch) channels") }
            if !format.isEmpty { sound.append(Row(text: format.joined(separator: " · "), spoken: format.joined(separator: ", ").replacingOccurrences(of: "kHz", with: "kilohertz"))) }
            var timing: [String] = []
            if let b = f.soundBehind, b >= 0 { timing.append("\(b) ms behind the picture") }
            if let l = f.soundLate { timing.append("\(l) late") }
            if !timing.isEmpty { sound.append(Row(text: timing.joined(separator: " · "), spoken: timing.joined(separator: ", ").replacingOccurrences(of: " ms ", with: " milliseconds "))) }
            if !sound.isEmpty { out.append(Section(title: "Sound", rows: sound, graphAfter: nil)) }
        }

        // Microphone, only while the Mac hears it
        if let mic = f.microphone {
            var format: [String] = []
            if let c = mic.codec { format.append(c.uppercased()) }
            if let r = mic.rate { format.append("\(number(Double(r) / 1000)) kHz") }
            if let ch = mic.channels { format.append(ch == 1 ? "mono" : ch == 2 ? "stereo" : "\(ch) channels") }
            if let b = mic.bitrate { format.append("\(number(Double(b) / 1000)) kbps") }
            var rows: [Row] = []
            if !format.isEmpty {
                rows.append(Row(text: format.joined(separator: " · "), spoken: format.joined(separator: ", ")
                    .replacingOccurrences(of: "kHz", with: "kilohertz").replacingOccurrences(of: "kbps", with: "kilobits a second")))
            }
            var sent: [String] = []
            if let p = mic.packets { sent.append("\(p) packets a second") }
            sent.append("\(mic.dropped) dropped in the last minute")
            rows.append(Row(text: sent.joined(separator: " · "), spoken: sent.joined(separator: ", ")))
            out.append(Section(title: "Microphone", rows: rows, graphAfter: nil, levelAfter: 1))
        }
        return out
    }

    /// Why the Mac sent no more frames in its last second, as its own counts tell it: its encoder had no room for a tenth or
    /// more of what was captured, or what it shows changed fewer times than the stream's rate allows (`rate`, less a tenth:
    /// the Mac sends a picture only when something changed). Nil when it kept to the rate, showed nothing new, or does not
    /// say.
    enum MacLimit: Equatable {
        case encoder(skipped: Int, captured: Int)
        case picture(changes: Int)
    }
    static func macLimit(captured: Int?, skipped: Int?, rate: Int?) -> MacLimit? {
        guard let captured, captured > 0 else { return nil }
        if let skipped, skipped >= 3, skipped * 10 >= captured { return .encoder(skipped: skipped, captured: captured) }
        if let rate, captured * 10 < rate * 9 { return .picture(changes: captured) }
        return nil
    }

    /// "Sill 0.7.1 (4)".
    static func appVersionText(_ f: Figures) -> String? {
        guard f.appVersion != nil || f.appBuild != nil else { return nil }
        return "Sill" + (f.appVersion.map { " \($0)" } ?? "") + (f.appBuild.map { " (\($0))" } ?? "")
    }

    static func streamingText(_ s: Streaming) -> String? {
        switch s {
        case .nothing: return "Streaming nothing"
        case .window(let app): return app.isEmpty ? "A window" : "A window of \(app)"
        case .desktop(let stop): return stop.map { "Desktop \($0)" } ?? "The Desktop"
        case .virtualDesktop(let w, let h, let scale, let hz):
            var text = "Virtual Desktop"
            if let w, let h { text += " \(w)×\(h)" + (scale.map { " @\($0)×" } ?? "") }
            if let hz { text += " · \(hz) Hz" }
            return text
        }
    }

    /// The text the Copy button puts on the pasteboard, for a bug report: what it is, when, both apps' versions, then a
    /// line per row in the panel's words under each section's title. Every row that names a person or a place (the
    /// Mac's name) is left out, and the figures carry no device name, address or pairing identity to begin with.
    static func copied(_ f: Figures, at date: Date, timeZone: TimeZone = .current) -> String {
        var lines = ["Sill Stats for Nerds", timestamp(date, timeZone: timeZone)]
        var versions: [String] = []
        if let v = appVersionText(f) { versions.append(v.replacingOccurrences(of: "Sill", with: "Sill for \(f.deviceKind)")) }
        if let m = f.macSill { versions.append("Sill for Mac \(m)") }
        if !versions.isEmpty { lines.append(versions.joined(separator: " · ")) }
        for section in sections(f) {
            let rows = section.rows.filter { !$0.named }
            guard !rows.isEmpty else { continue }
            lines.append("")
            lines.append(section.title)
            lines.append(contentsOf: rows.map(\.text))
            if section.title == "Picture", f.history.count >= 2 {
                lines.append("Frames a second, last minute: low \(f.history.min() ?? 0), high \(f.history.max() ?? 0)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// "2026-12-21 14:03:22 -0500".
    static func timestamp(_ date: Date, timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return f.string(from: date)
    }

    /// "18.4": megabits a second to a tenth under 100, whole above.
    static func mbps(_ v: Double) -> String {
        guard v.isFinite, v > 0, v < most else { return "0" }
        return v < 100 ? String(format: "%.1f", v) : String(Int(v.rounded()))
    }

    /// "412.3": bytes as megabytes (10^6) to a tenth.
    static func megabytes(_ bytes: Int64) -> String {
        String(format: "%.1f", Double(max(0, bytes)) / 1_000_000)
    }

    /// Past this a figure is no measurement, whoever sent it, and too large to count with as a whole number.
    static let most = 1e12

    /// "2", "0.75", "4.1": at most two decimals, none when whole; "–" for what is no measurement (a Mac's figures come as
    /// it sends them, and one far too large would end the app here).
    static func number(_ v: Double) -> String {
        guard v.isFinite, abs(v) < most else { return "–" }
        let r = (v * 100).rounded() / 100
        if r == r.rounded() { return String(Int(r)) }
        var s = String(format: "%.2f", r)
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }

    /// The minute's frames-a-second history with this second's added, at most 60.
    static func history(_ old: [Int], adding fps: Int) -> [Int] {
        Array((old + [max(0, fps)]).suffix(60))
    }

    /// The average change between consecutive round trips of a second (RFC 3550's idea, without its smoothing), whole
    /// milliseconds; nil with fewer than two.
    static func jitter(_ samples: [Double]) -> Int? {
        guard samples.count >= 2 else { return nil }
        var sum = 0.0
        for i in 1..<samples.count { sum += abs(samples[i] - samples[i - 1]) }
        let j = sum / Double(samples.count - 1)
        return j.isFinite && j < most ? Int(j.rounded()) : nil
    }

    // MARK: The link and the Mac's frames (Noah, 2026-12-22: "Can this be added to stats for nerds as well?")

    /// The route with what the Mac can read of its link: "Wired, 480 Mb/s" over the USB cable (USB 2 at 480, a faster one
    /// more), else how the Mac is on the network, "Wi‑Fi · Mac on Ethernet, 1 Gb/s". Only the route for a link that does
    /// not fit it (a cable's, while the stream has moved to Wi‑Fi), a later Mac's word, or an older Mac.
    static func routeText(_ route: String, link: String?, mbps: Int?) -> String {
        let speed = mbps.flatMap { $0 > 0 ? ", " + speedText($0) : nil } ?? ""
        switch link {
        case "cable": return route == String(localized: "Wired") ? route + speed : route
        case "ethernet": return route + " · Mac on Ethernet" + speed
        case "wifi": return route + " · Mac on Wi\u{2011}Fi" + speed
        default: return route
        }
    }

    /// "480 Mb/s", "1 Gb/s", "2.5 Gb/s": a link's speed, as cables and ports are sold.
    static func speedText(_ mbps: Int) -> String { mbps < 1000 ? "\(mbps) Mb/s" : "\(number(Double(mbps) / 1000)) Gb/s" }

    /// "target 30", and where a cable holds it under what the Quality asks: "target 160 (Quality asks 300, the cable carries less)".
    static func targetText(_ target: Int, asked: Int?) -> String {
        guard let asked, asked > target else { return "target \(target)" }
        return "target \(target) (Quality asks \(asked), the cable carries less)"
    }

    /// After "captured 76 · encoded 31": what was sent to this device, what waited for the encoder until a newer frame took
    /// its place, and what was kept back because the link was behind. Each only from a Mac that says it.
    static func framesAfter(skipped: Int?, sent: Int?, dropped: Int?) -> [String] {
        var out: [String] = []
        if let sent { out.append("sent \(sent)") }
        if let skipped { out.append("skipped \(skipped)" + (skipped > 0 ? " (encoder busy)" : "")) }
        if let dropped { out.append("dropped \(dropped)" + (dropped > 0 ? " (link busy)" : "")) }
        return out
    }

    // MARK: Where it sits

    enum Corner: CaseIterable, Equatable { case topLeading, topTrailing, bottomLeading, bottomTrailing }

    /// From the picture's area's edges, and between the overlay and anything it keeps off.
    static let inset: CGFloat = 8
    static let gap: CGFloat = 4

    /// The panel's least height: `panelLeast` where any corner or band has it, else `panelTight` (its title and two rows,
    /// scrolling). With the touch controller on, its triggers, D-pad, face buttons and sticks leave no 120 points free
    /// anywhere on a phone held sideways (the Duo's cover on its side has 102 between View and Menu and the sticks).
    static let panelLeast: CGFloat = 120
    static let panelTight: CGFloat = 88

    /// Where the panel goes: as `place` with `panelLeast`, else with `panelTight`; nil when neither has room (the strip
    /// shows then).
    static func placePanel(wanted: CGSize, minWidth: CGFloat, area: CGRect, keepOff: [CGRect]) -> CGRect? {
        place(wanted: wanted, minHeight: panelLeast, minWidth: minWidth, area: area, keepOff: keepOff)
            ?? place(wanted: wanted, minHeight: panelTight, minWidth: minWidth, area: area, keepOff: keepOff)
    }

    /// Where the overlay goes in `area` (the picture's, inside the safe area): the first corner of top left, top right,
    /// bottom left, bottom right where it stays `inset` inside the area and clear of every rectangle in `keepOff` (the
    /// bar's buttons, a chip, a notice, the Duo cover's camera, a touch controller's controls, …) by `gap`. Its width is
    /// `wanted.width`, or the area's less the insets when narrower; its height `wanted.height`, or as much as that corner
    /// has before a rectangle below (above) it, and never less than `minHeight`: the panel scrolls in what it is given.
    /// Where no corner has room (the touch controller's triggers in the top corners and its sticks in the bottom ones),
    /// the best free band (`better`: the tallest, up to what is wanted, then the highest, then the leftmost), in a column
    /// at the area's left edge or just right of a rectangle (`bandColumns`), below a rectangle and clear of the next, with
    /// the same least height (`band`).
    /// Nil when nothing has room: the overlay is not drawn there (the caller tries the strip, then nothing).
    static func place(wanted: CGSize, minHeight: CGFloat, minWidth: CGFloat, area: CGRect, keepOff: [CGRect]) -> CGRect? {
        guard wanted.width > 0, wanted.height > 0, area.width.isFinite, area.height.isFinite else { return nil }
        let usable = area.insetBy(dx: inset, dy: inset)
        guard !usable.isNull, usable.width > 0, usable.height > 0 else { return nil }
        let width = min(wanted.width, usable.width)
        guard width >= minWidth, width > 0 else { return nil }
        let blocks = keepOff.filter { !$0.isNull && !$0.isEmpty && $0.width.isFinite && $0.height.isFinite }
        for corner in Corner.allCases {
            let leading = corner == .topLeading || corner == .bottomLeading
            let top = corner == .topLeading || corner == .topTrailing
            let x = leading ? usable.minX : usable.maxX - width
            // The rectangles in this corner's column, each widened by the gap.
            let column = blocks.map { $0.insetBy(dx: -gap, dy: -gap) }.filter { $0.maxX > x && $0.minX < x + width }
            // Down from the top (up from the bottom) to the first rectangle in the column: one over the corner leaves no
            // height at all.
            if top {
                var limit = usable.maxY
                for b in column where b.maxY > usable.minY { limit = min(limit, b.minY) }
                let height = min(wanted.height, limit - usable.minY)
                if height >= minHeight, height > 0 { return CGRect(x: x, y: usable.minY, width: width, height: height) }
            } else {
                var limit = usable.minY
                for b in column where b.minY < usable.maxY { limit = max(limit, b.maxY) }
                let height = min(wanted.height, usable.maxY - limit)
                if height >= minHeight, height > 0 { return CGRect(x: x, y: usable.maxY - height, width: width, height: height) }
            }
        }
        var best: CGRect?
        for x in bandColumns(width: width, usable: usable, blocks: blocks) {
            guard let r = band(x: x, width: width, wanted: wanted.height, minHeight: minHeight, usable: usable, blocks: blocks) else { continue }
            if let b = best, !better(r, than: b) { continue }
            best = r
        }
        return best
    }

    /// The order of bands: the taller (up to what is wanted), then the higher, then the one further left.
    static func better(_ a: CGRect, than b: CGRect) -> Bool {
        let e: CGFloat = 0.0001
        if abs(a.height - b.height) > e { return a.height > b.height }
        if abs(a.minY - b.minY) > e { return a.minY < b.minY }
        return a.minX < b.minX - e
    }

    /// The columns a band may stand in: the area's left edge and just right of each rectangle, within the area. (Any
    /// other free place slides left, as tall, to one of them.)
    static func bandColumns(width: CGFloat, usable: CGRect, blocks: [CGRect]) -> [CGFloat] {
        ([usable.minX] + blocks.map { $0.maxX + gap }).filter { $0 >= usable.minX && $0 + width <= usable.maxX }
    }

    /// The best free band of the column at `x`, `width` wide, in `usable` (`better`): each starts at the area's top or at
    /// the bottom of a rectangle (widened by the gap) and runs down to the next one, `wanted` at most and `minHeight` at
    /// least.
    static func band(x: CGFloat, width: CGFloat, wanted: CGFloat, minHeight: CGFloat, usable: CGRect, blocks: [CGRect]) -> CGRect? {
        // A hair of slack, so that a rectangle exactly the gap beside the column (rounding either way) stays out of it.
        let column = blocks.map { $0.insetBy(dx: -gap, dy: -gap) }.filter { $0.minX < x + width - 0.0001 && $0.maxX > x + 0.0001 }
        let starts = ([usable.minY] + column.map(\.maxY).filter { $0 > usable.minY && $0 < usable.maxY }).sorted()
        var best: CGRect?
        for y in starts where !column.contains(where: { $0.minY <= y && $0.maxY > y }) {
            var limit = usable.maxY
            for b in column where b.minY > y { limit = min(limit, b.minY) }
            let height = min(wanted, limit - y)
            guard height >= minHeight, height > 0 else { continue }
            let r = CGRect(x: x, y: y, width: width, height: height)
            if let b = best, !better(r, than: b) { continue }
            best = r
        }
        return best
    }
}
