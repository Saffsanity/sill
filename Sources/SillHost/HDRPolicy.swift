import CoreGraphics
import CoreVideo
import Foundation
import ScreenCaptureKit
import StreamProtocol
import VideoToolbox

/// HDR on the Virtual Desktop, the Mac's side (a trial, branch hdr-trial; HostConfig.hdr, off by default): when this Mac can,
/// when it runs, when the Virtual Desktop is made anew for it, how it is captured and encoded, and when the encoder can't
/// hold the rate. Pure but for the constants it names; Tests/checks/hdr.
///
/// - **One encoder serves every device** (Noah, 2026-12-22: "all get today's picture"): HDR runs only while every connected
///   device's hello said its screen shows it. One that has said nothing yet is waited for (`helloWait`), and is sent no
///   10-bit frame meanwhile (StreamServer).
/// - **The display is HDR from its first settings or not at all.** Measured 2026-12-22 (macOS 27.3.1, M2 Pro): a display made
///   with transfer function 1 tells its apps there is room for 5 times white; one switched to it later goes on telling them
///   1.00, and an app at 8 times white draws plain white. So a change between off and on makes the Virtual Desktop anew
///   (`VirtualDesktopLife.Why.hdr`); between HLG and PQ only the stream starts again.
/// - **White.** macOS captures an ordinary app's white at 100 nits in PQ, which is where Apple's video convention has it
///   (CAEDRMetadata.h, AVFoundation), so Sill scales nothing: PQ's code for white is 0.508. In HLG Sill also takes macOS's
///   own place for it, 0.7489 measured; the standard's is 0.75.
enum HDRPolicy {
    // MARK: Whether this Mac can

    /// macOS 15 has ScreenCaptureKit's HDR capture, on Apple silicon alone (SCStream.h); `displayTakesIt`: the private mode
    /// initializer with a transfer function is there (VirtualDisplay.hdrProblem).
    static func macCan(macOS major: Int, appleSilicon: Bool, displayTakesIt: Bool) -> Bool {
        major >= 15 && appleSilicon && displayTakesIt
    }

    // MARK: When it runs

    /// What a connected device's hello said; `waiting` until it came, at most `helloWait`.
    enum Takes: Equatable { case waiting, yes, no }

    /// A device says its hello before anything else; one that has said none in this long never will (a test client).
    static let helloWait: Double = 1

    static func takes(helloSaid: Int??, connectedFor: Double) -> Takes {
        if let said = helloSaid { return HDRWire.deviceTakes(said) ? .yes : .no }
        return connectedFor < helloWait ? .waiting : .no
    }

    struct Seen: Equatable {
        var choice = HDRChoice.off
        var macCan = false
        /// HDR failed this run (its display was not made, its capture did not start): off until the choice changes.
        var refused = false
        /// The software encoder runs, which has no time for 10 bits.
        var software = false
        /// The Desktop streams on Sill's own display.
        var onSills = false
        /// Sill's display was made as an HDR one; nil while there is none.
        var displayHDR: Bool?
        var devices: [Takes] = []

        var wanted: Bool { choice.isOn && macCan && !refused }
        var everyDevice: Bool { !devices.isEmpty && devices.allSatisfy { $0 == .yes } }
    }

    /// The picture the stream has now: the choice, or off.
    static func runs(_ s: Seen) -> HDRChoice {
        s.wanted && !s.software && s.onSills && s.displayHDR == true && s.everyDevice ? s.choice : .off
    }

    /// Whether the Virtual Desktop is to be an HDR display. One that is stays one while a device that can't show HDR is
    /// connected, since it only streams the ordinary way then: a device that comes and goes never churns the Mac's displays.
    static func displayHDR(_ s: Seen) -> Bool { s.wanted && (s.displayHDR == true || s.everyDevice) }

    /// Whether the Virtual Desktop there is has to be made anew.
    static func remakes(_ s: Seen) -> Bool { s.displayHDR.map { $0 != displayHDR(s) } ?? false }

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
    static func encoderProperties(_ c: HDRChoice) -> [(key: CFString, value: CFTypeRef, must: Bool)] {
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
            p.append((kVTCompressionPropertyKey_MasteringDisplayColorVolume, masteringDisplay as CFData, false))
            p.append((kVTCompressionPropertyKey_ContentLightLevelInfo, lightLevels as CFData, false))
        }
        return p
    }

    private static func bigEndian(_ v: [Int], bytes: Int) -> Data { Data(v.flatMap { n in (0 ..< bytes).reversed().map { UInt8((n >> ($0 * 8)) & 255) } }) }
    /// The brightest an app on the Virtual Desktop is told it can be, in nits: 5 times ordinary white (macOS 27.3.1, whatever
    /// the device's own screen; there is no way to tell macOS another number, docs/steps/2026-12-23-hdr-trial.md), white at 100.
    /// Said as it is, not as 1000: Apple's tone mapping takes this number for the stream's brightest and makes room for it, so
    /// on a screen with less room than that ordinary white itself went darker (Core Image, 2026-12-23: with twice white's
    /// room, white came out at 90 in 100 with 1000 said and whole with 500; on a screen without HDR, 53 and 74). What an app
    /// draws past it all the same is cut off on the device. The device reads both from each keyframe, with no field of the wire.
    static let peakNits = 500
    /// P3 with D65's white, in green, blue, red order, 0.00002 a step; 0.005 nits to the peak.
    static let masteringDisplay = bigEndian([13250, 34500, 7500, 3000, 34000, 16000, 15635, 16450], bytes: 2) + bigEndian([peakNits * 10_000, 50], bytes: 4)
    /// The brightest pixel and the brightest frame's average, in nits.
    static let lightLevels = bigEndian([peakNits, 200], bytes: 2)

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

    // MARK: The lines (Sill.log), and the TEST ONLY hook

    static func words(_ c: HDRChoice) -> String { c.isOn ? "HDR (\(HDRWords.name(c)), 10-bit)" : "the 8-bit picture" }
    static func refusedLine(_ what: String) -> String { "HDR: \(what); the picture stays SDR until HLG or PQ is chosen again." }

    static let testVariable = "SILL_TEST_HDR"
    /// TEST ONLY: `SILL_TEST_HDR=1` on a test host: this Mac is said to be able to, its said Virtual Desktop to be HDR, and its
    /// software encoder encodes the test pattern in 10 bits. Nothing is made or captured. `SILL_TEST_HDR=hlg@6,pq@12,off@18`:
    /// that, and the choice changed at those seconds after the start, as a person's in Settings.
    static func testHook(environment: [String: String], testHost: Bool) -> (on: Bool, steps: [(choice: HDRChoice, at: Double)], line: String?) {
        guard let raw = environment[testVariable], !raw.isEmpty, raw != "0" else { return (false, [], nil) }
        guard testHost else { return (false, [], "\(testVariable) ignored: only a --synthetic test host takes it, never Sill.app.") }
        var steps: [(choice: HDRChoice, at: Double)] = []
        if raw != "1" {
            for part in raw.split(separator: ",") {
                let two = part.split(separator: "@")
                guard two.count == 2, let c = HDRChoice(rawValue: String(two[0])), let t = Double(two[1]), t.isFinite, t >= 0, t < 3600 else {
                    return (false, [], "\(testVariable)=\(raw) ignored: 1, or off, hlg and pq each with @seconds.")
                }
                steps.append((c, t))
            }
        }
        return (true, steps, "Test HDR: this host says it can, and encodes its test pattern in 10 bits (\(testVariable)).")
    }
}
