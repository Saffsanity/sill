import CoreGraphics
import CoreVideo
import Foundation
import ScreenCaptureKit
import StreamProtocol
import VideoToolbox

/// HDR, the Mac's side (HostConfig.hdr, off by default): when this Mac can, when it runs, when a
/// display of Sill's is made anew for it, how it is captured and encoded, and when the encoder can't hold the rate. Pure but
/// for the constants it names; Tests/checks/hdr.
///
/// - **Like for like** (Noah, 2026-12-23: "if a display is HDR in real life, the Duo matches it"): the choice allows
///   HDR, and what shows on the Mac says whether the stream is (`Shown`). A screen of the Mac's that goes over white now, and a window on
///   it, stream in HDR; an ordinary screen and its windows as ever; the Virtual Desktop is an HDR display while HDR is
///   chosen. A window Sill puts on its own display (Virtual Display) keeps what its screen gave it: that display is an HDR one
///   when the screen the window came from is (`stageHDR`).
/// - **One encoder serves every device** (Noah, 2026-12-22: "all get today's picture"): HDR runs only while every connected
///   device's hello said its screen shows it. One that has said nothing yet is waited for (`helloWait`), and is sent no
///   10-bit frame meanwhile (StreamServer).
/// - **The display is HDR from its first settings or not at all.** Measured 2026-12-22 (macOS 27.3.1, M2 Pro): on a display
///   switched to HDR later the window server says at once that HDR is on, but NSScreen goes on saying there is no room over
///   white, as an app is told. That was asked in the process that had made the display alone, and nothing was captured: whether
///   other apps are told so too is not known. So a change between off and on makes the Virtual Desktop anew, beside the one a
///   device shows, which then goes (`VirtualDesktopLife.Why.hdr`, `swap`). A window's display follows the same
///   rule, made anew by the switch that starts its stream again.
/// - **A Mac with no screen** (Noah, 2026-12-25: "Why can't a Mac with no screen attached get HDR on the display"): the display Sill makes for
///   it (HeadlessDesktopPolicy, #61) is an HDR one by the very rule of the Virtual Desktop (`displayHDR`), decided once, as it is made. It is the Mac's
///   only display, so it is never taken away for a change of Color: one made as an HDR display is sent in SDR at once,
///   one made without waits for its next make, and the log says so (`noScreenLine`).
/// - **It is a reference display** (VirtualDisplay.referenceAPI). Measured 2026-12-24 (hdr-display6), an HDR video of 203, 1,000 and
///   4,000 nits as macOS puts it on the display: 204, 1,004 and 3,972 captured. On an HDR display that is not one, macOS tones
///   the video down to 5 times white first: 137, 496 and 496, or 83, 237 and 496 for a video that says how bright it gets.
///   What an app draws over white by itself comes whole on either, and ordinary white is at 100 nits on both, so nothing ordinary
///   changes: an HDR video's own white (203 nits) is twice as bright as a white page beside it, as on a Mac screen with that room.
/// - **HDR is PQ, never HLG** (`HDRChoice.offered`). macOS does make HLG frames, unlabelled (no primaries, no curve): the same page
///   captured both ways reads the same light within 0.02 of white. But its HLG ends at 377 nits (ordinary white at 0.75, no
///   screen gamma), so on a reference display an HDR video's 400, 1,000 and 4,000 nits all come out alike.
/// - **White.** macOS captures an ordinary app's white at 100 nits in PQ, which is where Apple's video convention has it
///   (CAEDRMetadata.h, AVFoundation), so Sill scales nothing: PQ's code for white is 0.508. In HLG Sill also takes macOS's
///   own place for it, 0.7489 measured; the standard's is 0.75. Measured on Sill's own HDR display alone: where macOS puts
///   the white of a real HDR screen, whose own white may be 200 nits or 500, Scripts/hdr-screen.swift says on a Mac with one.
/// - **What is brighter than the device's screen** is the device's to fit: iOS's own tone mapping, by the room its screen has at that
///   moment (its brightness slider) and by the light fields the stream carries (`peakNits`). Sill cuts and scales nothing.
enum HDRPolicy {
    // MARK: Whether this Mac can

    /// macOS 15 has ScreenCaptureKit's HDR capture, on Apple silicon alone (SCStream.h). Whether Sill can also make an HDR
    /// display is another matter (`Seen.canMake`, VirtualDisplay.hdrProblem): without that the Mac's own screens still can.
    static func macCan(macOS major: Int, appleSilicon: Bool) -> Bool { major >= 15 && appleSilicon }

    /// The least that makes a screen of the Mac's an HDR one now: how many times ordinary white macOS says it goes to at most
    /// (`maximumPotentialExtendedDynamicRangeColorComponentValue`). An ordinary monitor says 1.00 (Noah's two, 2026-12-23), and
    /// so does one whose High Dynamic Range is off; a MacBook Air's screen says about 2, since macOS shows HDR on it too, and a
    /// MacBook Pro's XDR 16 (Apple's figures, not measured by Sill). Never what it goes to at this moment
    /// (`maximumExtended…`), which is 1.00 until something bright shows and moves with the brightness.
    static let leastRoom = 1.2
    static func isHDR(room: Double) -> Bool { room.isFinite && room >= leastRoom }
    /// How many times white PQ's light fields say an HDR display of Sill's shows (`peakNits` has why). Not what it can show: its
    /// apps are told 10.00, and a video's 4,000 nits come whole.
    static let sillsSaid = 5.0

    // MARK: When it runs

    /// What a connected device's hello said; `waiting` until it came, at most `helloWait`.
    enum Takes: Equatable { case waiting, yes, no }

    /// A device says its hello before anything else; one that has said none in this long never will (a test client).
    static let helloWait: Double = 1

    static func takes(helloSaid: Int??, connectedFor: Double) -> Takes {
        if let said = helloSaid { return HDRWire.deviceTakes(said) ? .yes : .no }
        return connectedFor < helloWait ? .waiting : .no
    }

    /// The display that streams: the Desktop's, or the one its window is on.
    enum Shown: Equatable {
        /// None to judge: the test pattern, nothing streams, a display macOS lists no screen for.
        case none
        /// A display of Sill's, made as an HDR one or not.
        case sills(hdr: Bool)
        /// One of the Mac's own, and how many times white it goes to (`leastRoom`).
        case screen(room: Double)

        var isHDR: Bool {
            switch self {
            case .none: return false
            case .sills(let hdr): return hdr
            case .screen(let room): return HDRPolicy.isHDR(room: room)
            }
        }
        /// How many times white the stream says what it shows can be (`peakNits`).
        var said: Double { if case .screen(let room) = self { return room } else { return sillsSaid } }
    }

    struct Seen: Equatable {
        var choice = HDRChoice.off
        var macCan = false
        /// A stream in HDR did not start where the same one in SDR did: off until the choice changes.
        var refused = false
        /// Sill can make an HDR display, and none failed since the choice changed.
        var canMake = true
        /// The software encoder runs, which has no time for 10 bits.
        var software = false
        /// The display that streams.
        var shown = Shown.none
        /// Sill's display (the Virtual Desktop's, or the one a window is put on) was made as an HDR one; nil while there is none.
        var displayHDR: Bool?
        /// Another in its place was no use since the choice changed (VirtualDesktopLife.swapEnd): it stays the way it was made.
        var staysAsMade = false
        var devices: [Takes] = []

        var wanted: Bool { choice.isOn && macCan && !refused }
        var everyDevice: Bool { !devices.isEmpty && devices.allSatisfy { $0 == .yes } }
    }

    /// The picture the stream has now: the choice, or off.
    static func runs(_ s: Seen) -> HDRChoice {
        s.wanted && !s.software && s.shown.isHDR && s.everyDevice ? s.choice : .off
    }

    /// Whether the Virtual Desktop is to be an HDR display. One that is stays one while a device that can't show HDR is
    /// connected, since it only streams the ordinary way then: a device that comes and goes never churns the Mac's displays.
    static func displayHDR(_ s: Seen) -> Bool { s.wanted && s.canMake && (s.displayHDR == true || s.everyDevice) }

    /// Whether the display Sill puts a window on (Virtual Display) is to be an HDR one: as the Virtual Desktop, and only for a
    /// window whose own screen is (`home`: the one it came from).
    static func stageHDR(_ s: Seen, home: Shown) -> Bool { home.isHDR && displayHDR(s) }

    /// Whether the Virtual Desktop there is has to be made anew.
    static func remakes(_ s: Seen) -> Bool { !s.staysAsMade && (s.displayHDR.map { $0 != displayHDR(s) } ?? false) }

    /// Sill's display for a Mac with no screen (`s`: it is that one), made before HDR could be on it: what the log says, once
    /// until it is made again or Color is chosen again. Nil while it is as it should be, and for an HDR one that is no longer
    /// asked to be, whose picture is SDR at once.
    static func noScreenLine(_ s: Seen) -> String? {
        guard s.displayHDR == false, remakes(s) else { return nil }
        return "HDR: Sill's display for this Mac, which has no screen, was made without HDR, and it is the only one: the picture stays SDR until "
            + "it is made again (its switch in Settings › Virtual Display off and on, or Sill opened again)."
    }

    // MARK: White

    /// Where ordinary white is in each curve, 0 to 1: PQ's 100 nits, as macOS captures it (measured) and as Apple's video
    /// convention has it; HLG's 75 in 100, the standard's own place (BT.2408), where macOS captures it too (0.7489 measured on
    /// 2026-12-23, a 10-bit step below; the top of the curve is 4.9 times white there, and what is brighter is cut off at it).
    /// Only a device's tile picture and the test pattern go by these: a capture is sent as it comes.
    static func white(_ c: HDRChoice) -> Double { code(timesWhite: 1, in: c) }

    /// The code of a grey `times` as bright as ordinary white, 0 to 1.
    static func code(timesWhite times: Double, in c: HDRChoice) -> Double {
        let t = max(0, times)
        switch c {
        case .off: return min(1, t)
        case .pq:
            let y = pow(min(1, t * 100 / 10_000), 2610.0 / 16384)
            return pow((3424.0 / 4096 + 2413.0 / 128 * y) / (1 + 2392.0 / 128 * y), 2523.0 / 32)
        case .hlg:
            // White at 0.75 is 0.265 of the curve's scene light; a screen's own gamma (1.2) is between the two.
            let a = 0.17883277, b = 0.28466892, c = 0.55991073
            let white = (exp((0.75 - c) / a) + b) / 12
            let e = min(1, white * pow(t, 1 / 1.2))
            return e <= 1.0 / 12 ? (3 * e).squareRoot() : a * log(12 * e - b) + c
        }
    }

    // MARK: The capture and the encoder

    /// The colours of a stream in `c`: BT.2020 with the chosen curve, as the parameter sets then say.
    static func transfer(_ c: HDRChoice) -> CFString {
        c == .hlg ? kCVImageBufferTransferFunction_ITU_R_2100_HLG : kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ
    }
    static func colorSpaceName(_ c: HDRChoice) -> CFString { c == .hlg ? CGColorSpace.itur_2100_HLG : CGColorSpace.itur_2100_PQ }
    /// 10-bit 4:2:0, which the encoder takes as it comes.
    static let pixelFormat = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
    /// BT.2020's matrix by CoreVideo's own constant, and never a string made here: SCStreamConfiguration keeps `colorMatrix`
    /// and `colorSpaceName` without holding them (`assign`, SCStream.h), and a string made for the call is gone by the
    /// capture's start, which then ends the whole process with an exception no `catch` sees (next/hdr-build's display tool,
    /// 2026-12-23: "Class objects may not be encoded"). `colorSpaceName`'s are CoreGraphics' constants too.
    static let matrix: CFString = kCVImageBufferYCbCrMatrix_ITU_R_2020

    /// The capture's settings for a stream in `c`, today's for `off` (WindowCapture adds the size, the rate and the rest).
    /// HDR: macOS's canonical-display way with the values set by hand, so macOS 15 has it too (26's HDR10 preset gives the
    /// same ones for PQ, and there is none for HLG).
    static func captureConfiguration(_ c: HDRChoice) -> SCStreamConfiguration {
        guard c.isOn, #available(macOS 15.0, *) else {
            let config = SCStreamConfiguration()
            config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            config.colorSpaceName = CGColorSpace.sRGB
            return config
        }
        let config = SCStreamConfiguration(preset: .captureHDRStreamCanonicalDisplay)
        config.pixelFormat = pixelFormat
        config.colorSpaceName = colorSpaceName(c)
        config.colorMatrix = matrix
        return config
    }

    /// The encoder's properties beside today's (which stay): Main 10 and the colours; for PQ, HDR10's mastering display and
    /// light levels. HLG with no HDR data for each frame: left to itself VideoToolbox adds Dolby Vision's to every HLG frame,
    /// which cost it more than half its rate with one frame inside (46 a second against 106 to 109 without it, 2026-12-23, M2
    /// Pro, 2804×1700; with two inside 118 to 119 in every form), and which has the screen treat each frame differently,
    /// wrong for a desktop.
    /// `must`: without it the picture would be wrong, so an encoder that refuses it is not used; the others are only hints.
    /// `room`: how many times white the stream says it can be (Shown.said), in PQ's light fields.
    static func encoderProperties(_ c: HDRChoice, room: Double = sillsSaid) -> [(key: CFString, value: CFTypeRef, must: Bool)] {
        guard c.isOn else { return [] }
        var p: [(key: CFString, value: CFTypeRef, must: Bool)] = [
            (kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_HEVC_Main10_AutoLevel, true),
            (kVTCompressionPropertyKey_ColorPrimaries, kCVImageBufferColorPrimaries_ITU_R_2020, true),
            (kVTCompressionPropertyKey_TransferFunction, transfer(c), true),
            (kVTCompressionPropertyKey_YCbCrMatrix, matrix, true),
        ]
        if c == .hlg {
            p.append((kVTCompressionPropertyKey_HDRMetadataInsertionMode, kVTHDRMetadataInsertionMode_None, false))
        } else {
            p.append((kVTCompressionPropertyKey_MasteringDisplayColorVolume, masteringDisplay(peakNits(room: room)) as CFData, false))
            p.append((kVTCompressionPropertyKey_ContentLightLevelInfo, lightLevels(peakNits(room: room)) as CFData, false))
        }
        return p
    }

    private static func bigEndian(_ v: [Int], bytes: Int) -> Data { Data(v.flatMap { n in (0 ..< bytes).reversed().map { UInt8((n >> ($0 * 8)) & 255) } }) }
    /// The brightest the stream says it gets, in nits, white at 100: 500 on a display of Sill's, a real screen's own room, never
    /// over `mostRoom`. A cue for the device's tone mapping, not a limit of Sill's: brighter light is sent as it is.
    /// The number is a trade. Apple's tone mapping makes room for what is said, so where the screen has less, everything goes
    /// darker, ordinary white too; and what is over it is shown as bright as it, all alike. Core Image, 2026-12-24, on a screen
    /// with 3 times white's room (Noah's iPhone Duo at full brightness said 2.9): white at 92 in 100 with 500 said, 79 with 800, 72 with
    /// 1,000, 57 with 4,000; with 4,000 said 1,000, 2,000 and 4,000 nits still differ, with 1,000 or less they do not. 500 is what Noah saw
    /// that night ("Seems really bright", the steps told apart up to the last one or two, which is more than Core Image shows of 500), and a desktop is mostly white pages. Whether his
    /// iPhone goes by the number at all: `-SillHDRCompare 2`. The device reads both from each keyframe, with no field of the wire.
    static func peakNits(room: Double) -> Int { Int((min(max(room.isFinite ? room : 1, 1), mostRoom) * 100).rounded()) }
    /// 8 times white: the most an iPhone's screen says it goes to. A MacBook Pro's 16 said as it is would darken white itself
    /// where the device has less room (Core Image, 2026-12-23, on a screen with four times white's room: white at 77 in 100
    /// with 1600 nits said, 90 with 1000, 96 with 800, whole with 500).
    static let mostRoom = 8.0
    /// P3 with D65's white, in green, blue, red order, 0.00002 a step; 0.005 nits to the peak.
    static func masteringDisplay(_ nits: Int) -> Data {
        bigEndian([13250, 34500, 7500, 3000, 34000, 16000, 15635, 16450], bytes: 2) + bigEndian([nits * 10_000, 50], bytes: 4)
    }
    /// The brightest pixel and the brightest frame's average, in nits.
    static func lightLevels(_ nits: Int) -> Data { bigEndian([nits, min(200, nits)], bytes: 2) }

    // MARK: Whether the encoder holds the rate (the notice)

    /// The stream's seconds in HDR: `behindFor` moving ones in a row under nine tenths of the rate with the encoder the
    /// reason (it skipped frames the capture gave it) say it can't; as many that hold it say it can again. A still second (few
    /// frames came) says nothing. One a pipeline.
    struct Pace: Equatable {
        static let behindFor = 10
        /// A new session's first seconds (EncoderSecondPlace's measurements).
        static let settles = 2
        let rate: Int
        private var seen = 0
        private var slow: [Int] = []
        private var fine = 0
        /// About how many frames a second it encodes, while it can't hold the rate.
        private(set) var keepsUpAt: Int?

        init(rate: Int) { self.rate = rate }

        mutating func second(encoded: Int, skipped: Int) {
            seen += 1
            guard seen > Self.settles else { return }
            if encoded * 10 < rate * 9 {
                guard skipped * 20 >= rate else { return }           // still, or the capture gave no more
                fine = 0
                slow.append(encoded)
                if slow.count > Self.behindFor { slow.removeFirst() }
                if slow.count == Self.behindFor {
                    keepsUpAt = max(5, Int((Double(slow.reduce(0, +)) / Double(slow.count) / 5).rounded()) * 5)
                }
            } else {
                fine += 1
                if keepsUpAt == nil { slow = [] }
                if fine >= Self.behindFor { keepsUpAt = nil; slow = [] }
            }
        }
    }

    /// What is wrong with a captured frame's own word on its curve (its transfer function's name; nil for none), when it is not the
    /// one asked for: sent on, the stream would call it what it is not. Macs name PQ's; they leave HLG's out, whose light is right.
    static func wrongCurve(_ c: HDRChoice, said: String?) -> String? {
        guard c.isOn, said != transfer(c) as String, !(c == .hlg && said == nil) else { return nil }
        return "macOS's frames say \(said ?? "no curve") where \(curve(c)) was asked for"
    }

    // MARK: The lines (Sill.log), and the TEST ONLY hook

    /// The curve's own name, for the log alone: to a person it is HDR (HDRWords.name).
    static func curve(_ c: HDRChoice) -> String { c == .off ? "SDR" : c == .hlg ? "HLG" : "PQ" }
    static func words(_ c: HDRChoice) -> String { c.isOn ? "HDR (\(curve(c)), 10-bit)" : "the 8-bit picture" }
    static func refusedLine(_ what: String) -> String { "HDR: \(what); the picture stays SDR until HDR is chosen again." }
    static func displayRefusedLine(_ what: String) -> String { "HDR: \(what); Sill's displays stay SDR until HDR is chosen again." }
    /// As an HDR display of Sill's is up: `room`, how many times white macOS tells its apps it goes to (10.00 as a reference
    /// display, 5.00 as one that is not; 1.00 would mean they draw no HDR at all), nil before macOS lists its screen.
    static func displayLine(_ what: String, id: UInt32, reference: Bool, room: Double?) -> String {
        "HDR: \(what) is an HDR display (id \(id)), "
            + (reference ? "a reference display" : "not a reference display, which this macOS can't make: HDR videos are toned down on it") + ": "
            + (room.map { String(format: "macOS tells its apps there is room for %.2f times white", $0) } ?? "macOS does not list its screen yet") + "."
    }
    /// As a stream of one of the Mac's own screens, or of a window on it, starts while HDR is chosen: what macOS says of
    /// that screen, and what it streams in; nil for a display of Sill's, whose own line says it.
    static func screenLine(_ shown: Shown, runs: HDRChoice) -> String? {
        guard case .screen(let room) = shown else { return nil }
        let says = String(format: "HDR: macOS says this screen goes to %.2f times white", room)
        if runs.isOn { return says + ": sent in \(curve(runs))." }
        return says + (isHDR(room: room) ? ", and it is sent in SDR (a device, the encoder or an earlier failure stands in the way)." : ": sent in SDR, as it shows.")
    }

    static let testVariable = "SILL_TEST_HDR"
    /// TEST ONLY: `SILL_TEST_HDR=1` on a test host: this Mac is said to be able to, its said Virtual Desktop to be HDR, and its
    /// software encoder encodes the test pattern in 10 bits. Nothing is made or captured. `SILL_TEST_HDR=pq@6,off@18`:
    /// that, and the choice changed at those seconds after the start, as a person's in Settings (hlg too, as a test build's device sent it: SDR). `screen1=5@0,screen1=1@9`: the
    /// first of its said screens (SILL_TEST_DISPLAYS) goes to 5 times white from the start, and to plain white at 9 s, as High
    /// Dynamic Range turned on and off in System Settings; a screen not named goes to plain white.
    static func testHook(environment: [String: String], testHost: Bool)
        -> (on: Bool, steps: [(choice: HDRChoice, at: Double)], rooms: [(screen: Int, room: Double, at: Double)], line: String?) {
        guard let raw = environment[testVariable], !raw.isEmpty, raw != "0" else { return (false, [], [], nil) }
        guard testHost else { return (false, [], [], "\(testVariable) ignored: only a --synthetic test host takes it, never Sill.app.") }
        var steps: [(choice: HDRChoice, at: Double)] = [], rooms: [(screen: Int, room: Double, at: Double)] = []
        if raw != "1" {
            for part in raw.split(separator: ",") {
                let two = part.split(separator: "@")
                if two.count == 2, let t = Double(two[1]), t.isFinite, t >= 0, t < 3600 {
                    if let c = HDRChoice(rawValue: String(two[0])) { steps.append((c, t)); continue }
                    let said = two[0].split(separator: "=")
                    if said.count == 2, said[0].hasPrefix("screen"), let n = Int(said[0].dropFirst("screen".count)), n > 0,
                       let room = Double(said[1]), room.isFinite, room >= 1 { rooms.append((n, room, t)); continue }
                }
                return (false, [], [], "\(testVariable)=\(raw) ignored: 1, or off, hlg, pq and screen1=5 each with @seconds.")
            }
        }
        return (true, steps, rooms, "Test HDR: this host says it can, and encodes its test pattern in 10 bits (\(testVariable)).")
    }
}
