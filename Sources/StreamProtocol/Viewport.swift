import Foundation

/// Client → host: the size of the client's stream panel in device points and how it wants the
/// Mac window sized to it. Milestone 3's fallback path: rather than a virtual display, the host
/// resizes the real window through Accessibility.
///
/// `scale` is device points per Mac point for text. nil means "leave the Mac window alone"
/// (the default today). 1.0 fits the window to the panel at 1:1 points; 1.5 makes the window a
/// third smaller in Mac points so its content renders a third larger on the device; 0.8 the
/// reverse. Apps have minimum window sizes; the host clamps and streams whatever it actually got.
public struct Viewport: Codable, Hashable {
    public var width: Double
    public var height: Double
    public var scale: Double?
    /// The client draws its own pointer. Kept for compatibility; the host now always leaves the
    /// Mac cursor out of the video and streams its shape separately (`.cursorShape`).
    public var localCursor: Bool?
    /// The rate this device wants the stream at: its panel's ceiling (120 on ProMotion, 60
    /// elsewhere), or 60 while Low Power Mode caps the panel. nil (an older client) means 60.
    /// The host runs the stream at the highest rate among its connected clients and restarts the
    /// pipeline when that changes.
    public var fps: Int?
    /// The room the picture has on this device with Sill's controls hidden (`ViewportRoom`; phase 2b of
    /// docs/virtual-desktop-plan.md as revised 2026-11-18). The Virtual Desktop is sized to the panel (`width`,
    /// `height`: the space the picture has now, as the stage fits a window to it; Noah, 2026-11-24); the room, the same
    /// whether the controls show or not, tells the host whether a new panel is a turn, a fold or a resized window (the
    /// room changed: followed once still) or Full Screen turned on or off (the room the same: followed at once). Nil from
    /// every device before 2b: a host follows its panel as a turn then. An older host skips the key. A host from 2b
    /// refuses a viewport whose room is out of bounds whole, as it refuses a side (`ViewportBounds.refusal`), and a device
    /// from 2b holds it to them (`held`).
    public var room: ViewportRoom?
    /// The screen the picture is on (`ViewportScreen`, 2026-11-25): its pixels, its pixels a point and whether it is an
    /// iPhone's, so a Mac sizes the Virtual Desktop pixel for pixel on an iPhone (Noah, 2026-11-24: "middle one for
    /// iPhones, and leaving iPads as they are"). Nil from every device before it: the Mac sizes such a device as before
    /// (the 800-point floor). An older host skips the key; a host never refuses a viewport for it (`ViewportBounds.screen`
    /// takes one within its bounds, else none), and a device holds it (`held`).
    public var screen: ViewportScreen?

    public init(width: Double, height: Double, scale: Double?, localCursor: Bool? = nil, fps: Int? = nil,
                room: ViewportRoom? = nil, screen: ViewportScreen? = nil) {
        self.width = width; self.height = height; self.scale = scale; self.localCursor = localCursor; self.fps = fps
        self.room = room
        self.screen = screen
    }
}

/// The screen a device's picture is on (2026-11-25), in every viewport of a device from then on: its own pixels, held
/// upright (UIScreen's `nativeBounds`: an iPhone 15 Pro's 1179 × 2556, an iPad Pro 13-inch's 2064 × 2752), the pixels a
/// point Sill draws the picture at (UIScreen's `scale`: 3 on an iPhone 15 Pro, 2 on an iPad), and whether it is an
/// iPhone's (UIDevice's idiom: the iPhone Duo's both screens; false on an iPad). The iPhone Duo's window moves between
/// its two screens as it folds, so the viewport it sends then names the screen it is on now. The Mac reads it for the
/// Virtual Desktop alone: an iPhone's is made pixel for pixel, its picture's space counted in those pixels.
public struct ViewportScreen: Codable, Hashable {
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var scale: Double
    public var phone: Bool?
    /// The fastest this screen itself refreshes (2026-12-23): 120 on a ProMotion screen, also while Low Power Mode, a
    /// connection away from home or a Frame Rate limit has the device ask for 60 (`Viewport.fps`: what it wants now, never
    /// this), and 60 on one that cannot go faster. A Mac makes the Virtual Desktop at the fastest of its devices' (Noah,
    /// 2026-12-23: 60 "for such a device"). Nil from every device before it, and from one that does not know (a first run in
    /// Low Power Mode): the Mac then makes it at 120, as for every device until then. An older host skips the key.
    public var hz: Int?

    public init(pixelWidth: Int, pixelHeight: Int, scale: Double, phone: Bool?, hz: Int? = nil) {
        self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight; self.scale = scale; self.phone = phone; self.hz = hz
    }
}

/// The room Sill's picture has on a device with its controls hidden: Full Screen's (the device's FullScreenPolicy.room
/// for the person's Room choice), in the window's current orientation, in device points. The whole screen on an iPad;
/// clear of the Dynamic Island on an iPhone held sideways; the part above the fold in the Duo's laptop pose; the window
/// in Stage Manager or Split View. Sill's controls, its drawer, Settings or the keyboard coming and going never change
/// it (#312's rule); a turn, a fold or a resized window does: so a host tells the two apart.
public struct ViewportRoom: Codable, Hashable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) { self.width = width; self.height = height }
}

/// What a host takes from a device's viewport (kind 9): each side from 1 to 16384 points, and a text
/// scale, when there is one, from 0.25 to 4 (the Aa slider's 0.5 to 1.5, with room either way), and a
/// room's sides, when there is one (phase 2b), as the panel's. Any other viewport is refused whole: the host keeps the one before, takes nothing of the message (its
/// rate neither) and says so in a line that names the device (StreamCoordinator). Until 2026-10-29 a
/// host took any number greater than 0: a side of 1e300 points, or a scale of 1e-300 that made a
/// side infinite, reached the Mac window's fit (`fitToViewport`) and the virtual display's window
/// size, whose log lines turned it into an Int, which traps, and the host died with every device's
/// session (security scan, finding 4). JSON itself carries no NaN or infinity: JSONDecoder refuses
/// `NaN`, `Infinity` and `1e999`, and the host refuses a payload that does not decode too.
///
/// Every device build sends its panel, a few hundred to a few thousand points a side, with a scale
/// of 0.5 to 1.5 or none, so no device is refused (the compatibility floor), and a device holds what
/// it sends to the same bounds (`held`). The rate is the host's own rule: `wantedFPS` holds it to 24
/// to the Mac's limit, and a rate JSON cannot give as an Int does not decode.
///
/// Pure: Foundation only. Tests/checks/viewport-bounds.
public enum ViewportBounds {
    /// Each side's range, in device points: an iPad Pro's panel is 1376 points wide, a Stage Manager
    /// window on a large external display a few thousand.
    public static let sides: ClosedRange<Double> = 1...16384
    /// The text scale's range, device points per Mac point.
    public static let scales: ClosedRange<Double> = 0.25...4

    /// Why a host refuses `v`, for its line: "width 1e+300 (1 to 16384 points)", each field out of its
    /// range, joined by ", ". Nil when the host takes `v`. A NaN is in no range.
    public static func refusal(_ v: Viewport) -> String? {
        let points = "(\(number(sides.lowerBound)) to \(number(sides.upperBound)) points)"
        var why: [String] = []
        if !sides.contains(v.width) { why.append("width \(number(v.width)) \(points)") }
        if !sides.contains(v.height) { why.append("height \(number(v.height)) \(points)") }
        if let s = v.scale, !scales.contains(s) {
            why.append("scale \(number(s)) (\(number(scales.lowerBound)) to \(number(scales.upperBound)))")
        }
        if let r = v.room {
            if !sides.contains(r.width) { why.append("room width \(number(r.width)) \(points)") }
            if !sides.contains(r.height) { why.append("room height \(number(r.height)) \(points)") }
        }
        return why.isEmpty ? nil : why.joined(separator: ", ")
    }

    /// What a device sends for `v`: each side held to `sides` and a scale to `scales`, so no host
    /// refuses it; a scale that is not a positive number becomes none, the Mac window left alone; the
    /// room's sides held to `sides` too, and a room with a side that is not a positive number none (the
    /// host takes the panel); a screen outside `screen`'s bounds none. Nil, nothing to send, while a side
    /// is not a positive number (a panel not measured yet).
    public static func held(_ v: Viewport) -> Viewport? {
        guard v.width.isFinite, v.height.isFinite, v.width > 0, v.height > 0 else { return nil }
        var held = v
        held.width = min(max(v.width, sides.lowerBound), sides.upperBound)
        held.height = min(max(v.height, sides.lowerBound), sides.upperBound)
        held.scale = v.scale.flatMap { $0.isFinite && $0 > 0 ? min(max($0, scales.lowerBound), scales.upperBound) : nil }
        held.room = v.room.flatMap { r in
            guard r.width.isFinite, r.height.isFinite, r.width > 0, r.height > 0 else { return nil }
            return ViewportRoom(width: min(max(r.width, sides.lowerBound), sides.upperBound),
                                height: min(max(r.height, sides.lowerBound), sides.upperBound))
        }
        held.screen = v.screen.flatMap { ViewportBounds.screen($0) }
        return held
    }

    /// A screen's pixels a side a host takes (`screen`): an iPad Pro 13-inch's longer side is 2752.
    public static let screenPixels: ClosedRange<Int> = 1...32768
    /// Its pixels a point: Apple's screens draw at 1, 2 or 3.
    public static let screenScales: ClosedRange<Double> = 1...4
    /// Its own fastest refresh rate (`ViewportScreen.hz`): the least Sill streams at, to past any screen made now.
    public static let screenRates: ClosedRange<Int> = 24...1000

    /// The screen `s` as a host takes it: each side within `screenPixels` and its scale within `screenScales`, else none
    /// (the host sizes that device as one that sends none). Never a reason to refuse the viewport: a device that sent a
    /// screen this host's bounds do not hold (a screen larger than any Apple makes now) is served as before. A rate outside
    /// `screenRates` is none, the rest of the screen taken.
    public static func screen(_ s: ViewportScreen) -> ViewportScreen? {
        // A NaN or an infinity is in no range.
        guard screenPixels.contains(s.pixelWidth), screenPixels.contains(s.pixelHeight),
              screenScales.contains(s.scale) else { return nil }
        var s = s
        if let hz = s.hz, !screenRates.contains(hz) { s.hz = nil }
        return s
    }

    /// A number for a log line as `Int(x)` prints it, toward zero ("1512" for 1512.7), without its
    /// trap: one no Int holds (a NaN, an infinity, 1e300) prints as Swift prints the Double ("nan",
    /// "inf", "1e+300"). The host's lines that print a size from a device's viewport use it.
    public static func whole(_ x: Double) -> String {
        if let i = Int(exactly: x.rounded(.towardZero)) { return String(i) }
        return "\(x)"
    }

    public static func whole(_ x: CGFloat) -> String { whole(Double(x)) }

    /// "1512×949", each side as `whole` prints it.
    public static func whole(_ s: CGSize) -> String { "\(whole(s.width))×\(whole(s.height))" }

    /// A number exactly as it came, for a refusal: a whole one without ".0" ("-1", "16385"), any other
    /// as Swift prints the Double ("0.1", "1e-300", "nan").
    public static func number(_ x: Double) -> String {
        if x == x.rounded(), let i = Int(exactly: x) { return String(i) }
        return "\(x)"
    }
}

/// Client → host once a second while connected. Lets the Mac's log show what the device sees,
/// which is how the latency number gets measured without a screenshot of the device.
///
/// A current client measures every frame and several pings a second, and each report covers the
/// second since the one before. The first four fields are the ones every host requires, so they
/// keep carrying the typical value: that second's median, or -1 when the second had no sample
/// (no frame arrived, no pong came back) rather than an older number repeated. The maxima came
/// later as optional fields: an older host ignores them, and nil means an older client, whose
/// frame age and rtt are single samples.
public struct ClientStats: Codable, Hashable {
    public var fps: Int
    public var frameAgeMs: Int      // host encode timestamp → received on the device (clocks assumed synced)
    public var rttMs: Int           // ping round trip
    public var device: String       // model name, so several clients can be told apart
    /// The worst frame age of that second, -1 when no frame arrived. nil from an older client.
    public var frameAgeMaxMs: Int?
    /// The slowest round trip among that second's pongs, -1 when none came back. nil from an older client.
    public var rttMaxMs: Int?
    /// This device records the stream (#284, docs/recording-plan.md): true in every report from the
    /// recording's light ("Starting…" included) until its movie is closed, and left out otherwise, never
    /// false. Display only: a host shows it in its menu and its log (RecordingNotice) and acts on nothing.
    /// Nil from every device before it, and a host before it skips the key.
    public var recording: Bool?
    /// The Mac's sound (kind 43): that second's median of how far the sound trailed the picture as the
    /// device sees it, in ms, -1 for a second in which no sound played. Nil from a device that has
    /// played none this session, and from an older client.
    public var audioBehindMs: Int?
    /// The sound's packets of that second that came too late to play. Nil as `audioBehindMs`.
    public var audioLate: Int?
    /// This device's own name, as `Hello.name`: in every report of a session pinned to a saved Mac's key while
    /// the person has given one, so a name changed during a session reaches the Mac within a second. Display
    /// only, and only from a paired key (docs/names-plan.md). Nil from every device before it.
    public var name: String?
    /// The device's camera (kind 46), for the Mac's client line: frames sent that second, the kilobits a
    /// second they took, the frames dropped before sending (its pacing, a hand-over), and its pause
    /// (`CameraFormat.pauses`) while it pauses. Nil from a device whose camera does not run now (before
    /// 2026-12-22 a device went on saying its camera's last second after it stopped), and from an older
    /// client. Display only: the Mac never acts on them. Set after the initializer.
    public var cameraFps: Int?
    public var cameraKbps: Int?
    public var cameraDropped: Int?
    public var cameraPause: String?
    /// One line of the device's for the Mac's log, the only log a person can send: why Full Screen hid nothing, or what
    /// brought the controls back by itself (issue #472). In one report, then left out; only to a Mac this device is paired
    /// with. The host prints it, cleaned and cut, from a paired device alone (DeviceNote), and acts on nothing. Nil from
    /// every device before it, and a host before it skips the key. Set after the initializer.
    public var note: String?
    /// The picture between arriving and the device's screen (docs/frame-pace-plan.md), for the Mac's client line: frames
    /// the screen showed that second (by iOS's count, or with Picture Smoothing by the screen's own word), the screen's
    /// refreshes a second while the picture moved, frames a newer one overtook before the screen's next refresh, and the
    /// typical and the worst time from arriving to being on the screen, in ms. Each left out where the device does not
    /// know it, and nil from every device before them. Display only: the Mac never acts on them. Set after the
    /// initializer.
    public var shown: Int?
    public var screenHz: Int?
    public var overtaken: Int?
    public var showMs: Int?
    public var showMaxMs: Int?
    /// How evenly the frames filled the screen's refreshes that second (docs/frame-pacing-plan.md), beside those five and as
    /// optional: refreshes that showed the frame before again while the stream ran at the screen's rate, those of them for
    /// which the Mac had made no frame, the longest a frame stayed on the screen, in ms, and the frames the device's cushion
    /// held one refresh.
    public var repeats: Int?
    public var macSkips: Int?
    public var longestMs: Int?
    public var held: Int?

    /// What the Mac's client line says of those nine, a comma before each: ", shown 117, screen 120 Hz, 2 overtaken, on
    /// screen in 8/14 ms"; empty from a device that says none of them.
    public var paceWords: String {
        var words = ""
        if let shown { words += ", shown \(shown)" }
        if let screenHz { words += ", screen \(screenHz) Hz" }
        if let overtaken { words += ", \(overtaken) overtaken" }
        if let showMs { words += ", on screen in \(showMs)" + (showMaxMs.map { "/\($0)" } ?? "") + " ms" }
        if let repeats { words += ", \(repeats) repeated" + (macSkips.map { $0 > 0 ? " (\($0) this Mac skipped)" : "" } ?? "") }
        if let longestMs { words += ", longest \(longestMs) ms" }
        if let held, held > 0 { words += ", \(held) held" }
        return words
    }

    /// How much of the device's processor Sill itself used that second, in percent of one core to a tenth (ProcessorUse), for
    /// the Mac's client line: what a session costs the device's battery had no number. Left out where it is not known; nil from
    /// every device before it, and a host before it skips the key. Display only: the Mac never acts on it. Set after the
    /// initializer.
    public var cpu: Double?

    /// What the Mac's client line says of it: ", cpu 12%"; empty from a device that does not say, or says no such share.
    public var cpuWords: String {
        guard let cpu, cpu.isFinite, cpu >= 0 else { return "" }
        return ", cpu " + ProcessorUse.words(cpu)
    }

    /// This device's app icon, as `Hello.appIcon`, in every report: its Settings change it only during a session, and the
    /// change reaches the Mac within a second (issue #495). Display only, and only from a paired key. Nil from every
    /// device before it. Set after the initializer.
    public var appIcon: String?

    /// The bundle IDs of the few apps this device's widgets show whose icons it wants larger (SharpIcons, 2026-12-25): in the
    /// reports after the icons came, left out otherwise. A Mac takes it from a paired key alone. Set after the initializer.
    public var sharpIcons: [String]?

    public init(fps: Int, frameAgeMs: Int, rttMs: Int, device: String,
                frameAgeMaxMs: Int? = nil, rttMaxMs: Int? = nil, audioBehindMs: Int? = nil, audioLate: Int? = nil,
                recording: Bool? = nil, name: String? = nil) {
        self.fps = fps; self.frameAgeMs = frameAgeMs; self.rttMs = rttMs; self.device = device
        self.frameAgeMaxMs = frameAgeMaxMs; self.rttMaxMs = rttMaxMs
        self.audioBehindMs = audioBehindMs; self.audioLate = audioLate
        self.recording = recording
        self.name = name
    }

    /// A host's count of the sound's late packets since its last stats line (StreamServer), with one
    /// report's `audioLate` added: a missing or negative count adds nothing, and the sum stops at
    /// Int.max. The count is the device's own number, and `+` traps past Int.max: until 2026-10-29 two
    /// reports of Int.max within the line's 1.5 s ended Sill and every device's session (found in the
    /// review of the security scan's finding 4). Pure: Tests/checks/viewport-bounds.
    public static func lateSince(_ count: Int, adding late: Int?) -> Int {
        let more = max(0, late ?? 0)
        return count > Int.max - more ? Int.max : count + more
    }
}

/// Host → device (kind 50), sent just before each kind 14: whether that cursor is one of macOS's
/// standard cursors (the arrow, the I-beam, a hand, a resize arrow…) or an app's own (a drawing app's
/// brush outline, a tool's cursor). A device shows a hovering Apple Pencil's pointer only over an
/// app's own, so a brush preview is under the Pencil and an arrow never is (PointerPresence). A
/// device that gets no kind 50 before a kind 14 (a Mac from before it) takes that cursor as standard.
/// Optional for later fields, as HostSettings.swift's rules say.
public struct CursorKind: Codable, Equatable, Sendable {
    public var standard: Bool?
    public init(standard: Bool?) { self.standard = standard }
}

/// The Mac's current cursor, so the client can draw the same shape (arrow, I-beam, resize, hand…)
/// under its own pointer. hotspot and size are in Mac points; the PNG is the cursor's best
/// representation (usually 2×). Layout: hotX, hotY, width, height as Float32 big-endian, then PNG.
public enum CursorShapeBlob {
    public static func encode(hotspot: CGPoint, size: CGSize, png: Data) -> Data {
        var d = Data(capacity: 16 + png.count)
        for v in [Float(hotspot.x), Float(hotspot.y), Float(size.width), Float(size.height)] {
            d.appendBigEndian(v.bitPattern)
        }
        d.append(png)
        return d
    }
    /// The most points a cursor may be across (macOS's own, at its largest, is far smaller).
    public static let maxPoints: CGFloat = 2048

    /// Nil for one that no Mac draws: no size, one past `maxPoints`, or a hotspot as far away (a layer given a size that is
    /// not a number ends the app).
    public static func decode(_ d: Data) -> (hotspot: CGPoint, size: CGSize, png: Data)? {
        guard d.count > 16 else { return nil }
        func f(_ i: Int) -> CGFloat { CGFloat(Float(bitPattern: d.readBigEndian(UInt32.self, at: i * 4))) }
        guard f(2) > 0, f(3) > 0, f(2) <= maxPoints, f(3) <= maxPoints, abs(f(0)) <= maxPoints, abs(f(1)) <= maxPoints else { return nil }
        return (CGPoint(x: f(0), y: f(1)), CGSize(width: f(2), height: f(3)), d.subdata(in: (d.startIndex + 16)..<d.endIndex))
    }
}
